def handler(event, context):
    return {"generation": "first", "request": event.get("request")}
