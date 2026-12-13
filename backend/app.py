import os
import io
import json
import uuid
from pathlib import Path
from datetime import datetime, timezone
from functools import wraps, lru_cache

import boto3
import jwt

from flask import Flask, request, jsonify, g
from jwt import PyJWKClient
from azure.identity import ManagedIdentityCredential
from azure.keyvault.secrets import SecretClient
from boto3.dynamodb.conditions import Key
from PIL import Image

BASE = Path(__file__).resolve().parent
FRONTEND = BASE / "frontend"

if not FRONTEND.exists():
    FRONTEND = BASE.parent / "frontend"

app = Flask(
    __name__,
    static_folder=str(FRONTEND),
    static_url_path="/static"
)

app.config["MAX_CONTENT_LENGTH"] = 6 * 1024 * 1024


@lru_cache(maxsize=1)
def aws_services():
    vault = SecretClient(
        vault_url=os.environ["KEY_VAULT_URL"],
        credential=ManagedIdentityCredential()
    )

    credentials = json.loads(
        vault.get_secret("aws-backend-credentials").value
    )

    session = boto3.Session(
        aws_access_key_id=credentials["access_key_id"],
        aws_secret_access_key=credentials["secret_access_key"],
        region_name=os.environ["AWS_DEFAULT_REGION"]
    )

    return (
        session.client("s3"),
        session.resource("dynamodb").Table(
            os.environ["TABLE_NAME"]
        )
    )


@lru_cache(maxsize=1)
def jwks_client():
    tenant = os.environ["ENTRA_TENANT_ID"]

    return PyJWKClient(
        f"https://login.microsoftonline.com/{tenant}/discovery/v2.0/keys"
    )


def require_auth(function):
    @wraps(function)
    def wrapper(*args, **kwargs):
        header = request.headers.get("Authorization", "")

        if not header.startswith("Bearer "):
            return jsonify(error="Sign-in required"), 401

        token = header.split(" ", 1)[1]
        tenant = os.environ["ENTRA_TENANT_ID"]

        try:
            signing_key = jwks_client().get_signing_key_from_jwt(token)

            claims = jwt.decode(
                token,
                signing_key.key,
                algorithms=["RS256"],
                audience=os.environ["ENTRA_API_CLIENT_ID"],
                issuer=f"https://login.microsoftonline.com/{tenant}/v2.0",
                options={
                    "require": ["exp", "iss", "aud", "oid", "tid"]
                }
            )

            if claims.get("tid") != tenant:
                return jsonify(error="Invalid tenant"), 403

            if claims.get("azp") != os.environ["ENTRA_FRONTEND_CLIENT_ID"]:
                return jsonify(error="Invalid client"), 403

            if "access_as_user" not in claims.get("scp", "").split():
                return jsonify(error="Permission denied"), 403

            g.owner_id = str(uuid.UUID(claims["oid"]))

        except (jwt.exceptions.PyJWTError, ValueError):
            return jsonify(error="Invalid access token"), 401

        return function(*args, **kwargs)

    return wrapper


@app.get("/")
def index():
    return app.send_static_file("index.html")


@app.get("/health")
def health():
    return jsonify(status="ok")


@app.get("/api/config")
def config():
    return jsonify(
        tenantId=os.environ["ENTRA_TENANT_ID"],
        clientId=os.environ["ENTRA_FRONTEND_CLIENT_ID"],
        scope=os.environ["ENTRA_API_SCOPE"],
        measurementId=os.environ.get("GA_MEASUREMENT_ID", "")
    )


@app.get("/api/photos")
@require_auth
def list_photos():
    s3, table = aws_services()

    result = table.query(
        KeyConditionExpression=Key("owner_id").eq(g.owner_id)
    )

    photos = result.get("Items", [])

    while "LastEvaluatedKey" in result:
        result = table.query(
            KeyConditionExpression=Key("owner_id").eq(g.owner_id),
            ExclusiveStartKey=result["LastEvaluatedKey"]
        )
        photos.extend(result.get("Items", []))

    for photo in photos:
        photo["url"] = None

        if photo["status"] == "READY":
            photo["url"] = "/api/photos/" + photo["photo_id"] + "/image"

    photos.sort(
        key=lambda item: item.get("created_at", ""),
        reverse=True
    )

    return jsonify(photos)



@app.get("/api/photos/<uuid:photo_id>/image")
@require_auth
def get_photo_image(photo_id):
    s3, table = aws_services()

    item = table.get_item(
        Key={
            "owner_id": g.owner_id,
            "photo_id": str(photo_id)
        }
    ).get("Item")

    if not item or item["status"] != "READY":
        return jsonify(error="Photo not found"), 404

    obj = s3.get_object(
        Bucket=os.environ["PHOTO_BUCKET"],
        Key=item["object_key"]
    )

    with obj["Body"] as body:
        data = body.read()

    return app.response_class(
        data,
        mimetype=obj.get("ContentType", "application/octet-stream")
    )


@app.post("/api/photos")
@require_auth
def upload_photo():
    file = request.files.get("photo")
    title = request.form.get("title", "").strip()

    if not file or not title or len(title) > 100:
        return jsonify(error="Photo and valid title required"), 400

    data = file.read()

    if len(data) > 5 * 1024 * 1024:
        return jsonify(error="Maximum file size is 5 MB"), 400

    try:
        with Image.open(io.BytesIO(data)) as image:
            image_format = image.format

            if image_format not in ["JPEG", "PNG", "WEBP"]:
                return jsonify(error="Unsupported image type"), 400

            if max(image.size) > 4096:
                return jsonify(error="Image dimensions too large"), 400

            image.verify()

    except Exception:
        return jsonify(error="Invalid image"), 400

    content_types = {
        "JPEG": "image/jpeg",
        "PNG": "image/png",
        "WEBP": "image/webp"
    }

    photo_id = str(uuid.uuid4())
    object_key = f"uploads/{g.owner_id}/{photo_id}"

    s3, table = aws_services()

    item = {
        "owner_id": g.owner_id,
        "photo_id": photo_id,
        "title": title,
        "object_key": object_key,
        "status": "PENDING",
        "created_at": datetime.now(timezone.utc).isoformat()
    }

    table.put_item(Item=item)

    try:
        s3.put_object(
            Bucket=os.environ["PHOTO_BUCKET"],
            Key=object_key,
            Body=data,
            ContentType=content_types[image_format]
        )

    except Exception:
        table.delete_item(
            Key={
                "owner_id": g.owner_id,
                "photo_id": photo_id
            }
        )
        raise

    return jsonify(item), 201


@app.after_request
def security_headers(response):
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["Referrer-Policy"] = "no-referrer"

    if request.path.startswith("/api/"):
        response.headers["Cache-Control"] = "no-store"

    return response


@app.errorhandler(413)
def too_large(error):
    return jsonify(error="File too large"), 413


@app.errorhandler(500)
def internal_error(error):
    return jsonify(error="Internal server error"), 500


if __name__ == "__main__":
    app.run(host="127.0.0.1", port=5000)
