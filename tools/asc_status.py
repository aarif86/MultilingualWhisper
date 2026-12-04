"""Read-only App Store Connect status for Nasar Flow (CI only).

Shows recent TestFlight builds (processing, expiry), the App Store versions and
which build each one has attached. A version with no build attached is why App
Store Connect shows a placeholder icon. Uses the same API key secrets as
release.yml. Changes nothing.
"""
import base64
import json
import os
import time
import urllib.request

import jwt  # PyJWT

BUNDLE = 'com.multilingualwhisper.app'

key = base64.b64decode(os.environ['APPLE_API_KEY_BASE64']).decode()
token = jwt.encode(
    {'iss': os.environ['APPLE_API_ISSUER_ID'], 'iat': int(time.time()), 'exp': int(time.time()) + 900,
     'aud': 'appstoreconnect-v1'},
    key, algorithm='ES256', headers={'kid': os.environ['APPLE_API_KEY_ID'], 'typ': 'JWT'})


def get(path):
    req = urllib.request.Request('https://api.appstoreconnect.apple.com' + path,
                                 headers={'Authorization': f'Bearer {token}'})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read())


apps = get(f'/v1/apps?filter[bundleId]={BUNDLE}')['data']
if not apps:
    raise SystemExit(f'No app with bundle id {BUNDLE} in App Store Connect')
app = apps[0]
print('App:', app['attributes']['name'], app['id'])

builds = get(f"/v1/builds?filter[app]={app['id']}&sort=-uploadedDate&limit=10")
if not builds['data']:
    print('No builds found (still processing, or rejected - check email).')
for b in builds['data']:
    a = b['attributes']
    print(f"Build {a['version']}: processing={a['processingState']} uploaded={a['uploadedDate']} "
          f"expires={a.get('expirationDate')} expired={a.get('expired')}")

versions = get(f"/v1/apps/{app['id']}/appStoreVersions?filter[platform]=IOS&limit=5&include=build")['data']
for v in versions:
    a = v['attributes']
    build = get(f"/v1/appStoreVersions/{v['id']}/build")['data']
    attached = build['attributes']['version'] if build else 'NONE (placeholder icon until one is picked)'
    print(f"Version {a['versionString']}: state={a['appStoreState']} build attached={attached}")
