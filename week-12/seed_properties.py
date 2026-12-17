"""Load propertylite/rets_property_sample.csv into the Properties table.

Safe to run more than once: each row overwrites the item with the same L_ListingID.
Usage (from the repo root): python3 week-12/seed_properties.py
"""
import csv
from decimal import Decimal, InvalidOperation

import boto3

CSV_PATH = "propertylite/rets_property_sample.csv"
TEXT_FIELDS = {"L_ListingID", "L_City", "L_Status"}

table = boto3.resource("dynamodb", region_name="us-east-1").Table("Properties")


def to_item(row):
    item = {}
    for key, value in row.items():
        if value == "":
            continue
        if key in TEXT_FIELDS:
            item[key] = value
        else:
            try:
                item[key] = Decimal(value)
            except InvalidOperation:
                item[key] = value
    return item


with open(CSV_PATH, newline="") as f:
    rows = list(csv.DictReader(f))

with table.batch_writer() as batch:
    for row in rows:
        batch.put_item(Item=to_item(row))

print(f"Wrote {len(rows)} items to {table.name}")
