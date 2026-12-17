import csv, os
from decimal import Decimal
from flask import Flask, jsonify, request

app = Flask(__name__)

# In ECS, TABLE_NAME is set by the task definition, so the app reads DynamoDB.
# Locally, leave TABLE_NAME unset and it still reads the CSV like before.
TABLE_NAME = os.environ.get("TABLE_NAME")
DATA_PATH = os.environ.get("PROPERTY_DATA_PATH", "rets_property_sample.csv")

_table = None
if TABLE_NAME:
    import boto3

    _table = boto3.resource(
        "dynamodb", region_name=os.environ.get("AWS_REGION", "us-east-1")
    ).Table(TABLE_NAME)


def _clean(item):
    # DynamoDB returns numbers as Decimal, which jsonify can't serialize
    return {k: str(v) if isinstance(v, Decimal) else v for k, v in item.items()}


def load_properties():
    if _table is None:
        with open(DATA_PATH, newline="") as f:
            return list(csv.DictReader(f))
    items, kwargs = [], {}
    while True:
        resp = _table.scan(**kwargs)
        items.extend(_clean(i) for i in resp.get("Items", []))
        if "LastEvaluatedKey" not in resp:
            return items
        kwargs["ExclusiveStartKey"] = resp["LastEvaluatedKey"]


def get_one(listing_id):
    if _table is None:
        return next((r for r in load_properties() if r.get("L_ListingID") == listing_id), None)
    item = _table.get_item(Key={"L_ListingID": listing_id}).get("Item")
    return _clean(item) if item else None


@app.route("/health")
def health():
    return jsonify(status="ok", version="1.4")


@app.route("/properties")
def list_properties():
    city = request.args.get("city")
    rows = load_properties()
    if city:
        rows = [r for r in rows if r.get("L_City", "").lower() == city.lower()]
    rows.sort(key=lambda r: r.get("L_ListingID", ""))
    return jsonify(rows[:50])


@app.route("/properties/<listing_id>")
def get_property(listing_id):
    match = get_one(listing_id)
    if not match:
        return jsonify(error="not found"), 404
    return jsonify(match)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8080)
