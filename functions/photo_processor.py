import os
import boto3
from urllib.parse import unquote_plus
from botocore.exceptions import ClientError

table = boto3.resource("dynamodb").Table(
    os.environ["TABLE_NAME"]
)

def handler(event, context):
    processed = 0

    for record in event.get("Records", []):
        key = unquote_plus(record["s3"]["object"]["key"])
        parts = key.split("/")

        if len(parts) != 3 or parts[0] != "uploads":
            continue

        owner_id, photo_id = parts[1], parts[2]

        try:
            table.update_item(
                Key={
                    "owner_id": owner_id,
                    "photo_id": photo_id
                },
                UpdateExpression="SET #s = :status",
                ConditionExpression="attribute_exists(photo_id)",
                ExpressionAttributeNames={"#s": "status"},
                ExpressionAttributeValues={":status": "READY"}
            )
            processed += 1
            print(f"Photo processed: {photo_id}")

        except ClientError as error:
            if error.response["Error"]["Code"] != "ConditionalCheckFailedException":
                raise

    return {"processed": processed}
