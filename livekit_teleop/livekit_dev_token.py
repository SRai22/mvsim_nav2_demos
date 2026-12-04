#!/usr/bin/env python3
"""Mint a dev-only LiveKit JWT (HS256, stdlib only; keys match `livekit-server --dev`). usage: livekit_dev_token.py IDENTITY"""
import base64, hashlib, hmac, json, sys, time
b = lambda d: base64.urlsafe_b64encode(d).rstrip(b"=")
head = b(json.dumps({"alg": "HS256", "typ": "JWT"}).encode())
body = b(json.dumps({"iss": "devkey", "sub": sys.argv[1], "exp": int(time.time()) + 3600,
  "video": {"room": "teleop", "roomJoin": True, "canPublish": True, "canSubscribe": True,
            "canPublishData": True, "canUpdateOwnMetadata": True}}).encode())
sig = b(hmac.new(b"secret", head + b"." + body, hashlib.sha256).digest())
print((head + b"." + body + b"." + sig).decode())
