"""A fake Uber for simulator tests: answers the app's GraphQL operations with invented values.

    python3 Tests/fake_uber.py [mode]     mode: ok (default) | down | pricier | unknown | refuse
Launch the app with SIMCTL_CHILD_UBER_FAKE_API=http://127.0.0.1:8777
"""
import json
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer

MODE = sys.argv[1] if len(sys.argv) > 1 else "ok"
STATE = {"trip": None, "quotes": 0, "calls": []}

TRIP = {
    "uuid": "00000000-0000-4000-8000-000000000001", "clientStatus": "WaitingForPickup", "cancelable": True,
    "statusMessage": {"title": "Meet at pickup", "subtitle": "Driver is on the way"}, "etaStringShort": "4 min",
    "driver": {"name": "Alex"}, "fareString": "$12.34", "pinVerification": {"pin": "1234"},
    "vehicle": {"colorTranslatedName": "Grey", "make": "Toyota", "model": "Prius", "licensePlate": "TEST123"},
}


def product(uuid, view, name, e5, eta):
    return {"productUuid": uuid, "id": view, "displayName": name, "description": name, "etaStringShort": eta,
            "isAvailable": True, "is3p": False,
            "fares": [{"fare": "$%.2f" % (e5 / 1e5), "fareAmountE5": e5, "capacity": 4, "meta": "{\"fake\":true}"}]}


def answer(operation):
    if operation == "CurrentUser":
        return {"currentUser": {
            "lastSelectedPaymentProfileUuid": "pay-1",
            "paymentProfiles": [{"uuid": "pay-1", "tokenType": "braintree", "displayable": {"displayName": "Visa 4242"}}],
            "profiles": [{"uuid": "profile-1", "type": "Personal"}]}}
    if operation == "Products":
        STATE["quotes"] += 1
        bump = 300000 if MODE == "pricier" and STATE["quotes"] > 1 else 0
        return {"products": {"tiers": [{"products": [
            product("p-x", 1, "UberX", 1234000 + bump, "4 min"), product("p-c", 2, "Comfort", 1650000 + bump, "6 min")]}]}}
    if operation == "GetStatus":
        return {"status": {"clientStatus": "WaitingForPickup" if STATE["trip"] else "Looking", "trip": STATE["trip"]}}
    if operation == "TripRequest":
        if MODE == "refuse":
            return {"tripRequest": {"uuid": None, "errorCode": "rider_banned_test"}}
        STATE["trip"] = TRIP
        return {"tripRequest": {"uuid": TRIP["uuid"], "errorCode": None, "errorKey": None}}
    if operation == "TripCancel":
        STATE["trip"] = None
        return {"tripCancel": True}
    return None


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        operation = body["operationName"]
        STATE["calls"].append(operation)
        print(operation, flush=True)
        if MODE == "down" or (MODE == "unknown" and operation == "TripRequest"):
            self.send_response(502)
            self.end_headers()
            return
        data = answer(operation)
        payload = json.dumps({"data": data} if data else {"errors": [{"message": "x"}]}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def log_message(self, *args):
        pass


HTTPServer(("127.0.0.1", 8777), Handler).serve_forever()
