"""Fills in the App Store page from .github/appstore. It never submits the app for review.

Contact details for App Review are not in this public repository. They're copied from the seller's other
app in the same account (REVIEW_CONTACT_FROM), and never printed.
"""
import glob, hashlib, sys
sys.argv = sys.argv[:1]
exec(open(".github/scripts/appstore_status.py").read().split("def uploads()")[0])

SITE = "https://sunward.angrydevs.ca/"
VERSION = "9.0.2"
text = lambda name: open(".github/appstore/" + name).read().strip()
failed = []

def send(method, path, body=None, quiet=False):
    url = path if path.startswith("http") else "https://api.appstoreconnect.apple.com/" + (path if path.startswith("v2/") else "v1/" + path)
    request = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body else None,
                                     headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        answer = urllib.request.urlopen(request, timeout=60).read()
        return json.loads(answer) if answer else {}
    except urllib.error.HTTPError as error:
        details = "; ".join(e.get("detail", "") for e in json.loads(error.read() or b"{}").get("errors", []))
        if not quiet:
            failed.append(path)
            print("FAILED", method, path, error.code, details[:600])
        return None

def patch(kind, item, attributes=None, relationships=None, **more):
    data = {"type": kind, "id": item}
    if attributes: data["attributes"] = attributes
    if relationships: data["relationships"] = {k: {"data": {"type": t, "id": i}} for k, (t, i) in relationships.items()}
    done = send("PATCH", "%s/%s" % (kind, item), {"data": data}, **more)
    if done: print("ok", kind, ", ".join((attributes or relationships).keys()))
    return done

aid = app["id"]
patch("apps", aid, {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"})

info = get("apps/%s/appInfos" % aid)["data"][0]["id"]
patch("appInfos", info, relationships={"primaryCategory": ("appCategories", "UTILITIES"), "secondaryCategory": ("appCategories", "ENTERTAINMENT")})
for l in get("appInfos/%s/appInfoLocalizations" % info)["data"]:
    patch("appInfoLocalizations", l["id"], {"subtitle": "Stream your PC from Sunshine", "privacyPolicyUrl": SITE + "privacy.html"})

# Nothing in the app itself is age-sensitive. Apple wants all the answers at once.
YES_NO = ("advertising datingAndRelationships gambling healthOrWellnessTopics lootBox messagingAndChat parentalControls ageAssurance "
          "sharedLocation socialMedia socialMediaAgeRestricted unrestrictedWebAccess userGeneratedContent").split()
FREQUENCY = ("alcoholTobaccoOrDrugUseOrReferences contests gamblingSimulated gunsOrOtherWeapons medicalOrTreatmentInformation profanityOrCrudeHumor "
             "sexualContentGraphicAndNudity sexualContentOrNudity horrorOrFearThemes matureOrSuggestiveThemes violenceCartoonOrFantasy "
             "violenceRealisticProlongedGraphicOrSadistic violenceRealistic").split()
age = get("appInfos/%s/ageRatingDeclaration" % info)["data"]["id"]
patch("ageRatingDeclarations", age, {**{k: False for k in YES_NO}, **{k: "NONE" for k in FREQUENCY}})

# Left out for now: the EU needs the seller's trader declaration, mainland China an ICP filing
LEFT_OUT = "CHN AUT BEL BGR HRV CYP CZE DNK EST FIN FRA DEU GRC HUN IRL ITA LVA LTU LUX MLT NLD POL PRT ROU SVK SVN ESP SWE".split()
if not send("GET", "apps/%s/appAvailabilityV2" % aid, quiet=True):
    countries = [t["id"] for t in get("territories", limit=200)["data"]]
    if send("POST", "v2/appAvailabilities", {
            "data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True}, "relationships": {
                "app": {"data": {"type": "apps", "id": aid}},
                "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": "${%s}" % c} for c in countries]}}},
            "included": [{"type": "territoryAvailabilities", "id": "${%s}" % c, "attributes": {"available": c not in LEFT_OUT},
                          "relationships": {"territory": {"data": {"type": "territories", "id": c}}}} for c in countries]}):
        print("ok available in", len(countries), "countries")
else:
    changed = 0
    page = send("GET", "v2/appAvailabilities/%s/territoryAvailabilities?include=territory&limit=200" % aid)
    for row in page["data"]:
        wanted = row["relationships"]["territory"]["data"]["id"] not in LEFT_OUT
        if row["attributes"]["available"] != wanted:
            changed += bool(send("PATCH", "territoryAvailabilities/" + row["id"], {"data": {"type": "territoryAvailabilities", "id": row["id"], "attributes": {"available": wanted}}}))
    print("ok countries: %d changed, %d in the store" % (changed, sum(r["relationships"]["territory"]["data"]["id"] not in LEFT_OUT for r in page["data"])))
# Free
prices = send("GET", "appPriceSchedules/%s/manualPrices?include=appPricePoint" % aid, quiet=True) or {}
if not prices.get("data"):
    points = get("apps/%s/appPricePoints" % aid, **{"filter[territory]": "CAN", "limit": 200})["data"]
    free = [p["id"] for p in points if float(p["attributes"]["customerPrice"]) == 0][0]
    if send("POST", "appPriceSchedules", {
            "data": {"type": "appPriceSchedules", "relationships": {
                "app": {"data": {"type": "apps", "id": aid}}, "baseTerritory": {"data": {"type": "territories", "id": "CAN"}},
                "manualPrices": {"data": [{"type": "appPrices", "id": "${free}"}]}}},
            "included": [{"type": "appPrices", "id": "${free}", "attributes": {"startDate": None},
                          "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": free}}}}]}):
        print("ok price: free")
else:
    print("price already set:", [p["attributes"]["customerPrice"] for p in prices.get("included", []) if p["type"] == "appPricePoints"])

version = get("apps/%s/appStoreVersions" % aid)["data"][0]["id"]
patch("appStoreVersions", version, {"versionString": VERSION, "copyright": "2026 Rasool Bousaeidi; portions by the Moonlight contributors"})
builds = [b for b in get("builds", **{"filter[app]": aid, "limit": 5, "sort": "-uploadedDate"})["data"] if b["attributes"]["processingState"] == "VALID"]
patch("appStoreVersions", version, relationships={"build": ("builds", builds[0]["id"])})
print("build", builds[0]["attributes"]["version"])

review = {"notes": text("review-notes.txt"), "demoAccountRequired": False}
detail = (send("GET", "appStoreVersions/%s/appStoreReviewDetail" % version, quiet=True) or {}).get("data")
CONTACT = ("contactFirstName", "contactLastName", "contactPhone")
if not (detail and detail["attributes"].get("contactPhone")):
    for other in get("apps", **{"filter[bundleId]": os.environ.get("REVIEW_CONTACT_FROM", "-")})["data"]:
        for v in get("apps/%s/appStoreVersions" % other["id"])["data"]:
            found = (send("GET", "appStoreVersions/%s/appStoreReviewDetail" % v["id"], quiet=True) or {}).get("data")
            if found and found["attributes"].get("contactPhone") and found["attributes"].get("contactLastName") == "Bousaeidi":
                review.update({k: found["attributes"][k] for k in CONTACT}, contactEmail="sunward@angrydevs.ca")
                break
if detail:
    patch("appStoreReviewDetails", detail["id"], review)
else:
    send("POST", "appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": review,
         "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version}}}}})

local = get("appStoreVersions/%s/appStoreVersionLocalizations" % version)["data"][0]["id"]
patch("appStoreVersionLocalizations", local, {
    "description": text("description.txt"),
    "keywords": "sunshine,game streaming,remote desktop,pc games,stream,controller,trackpad,keyboard,low latency,host",
    "promotionalText": "Use your own PC from your iPhone or iPad: games, apps and the whole desktop. Connect to your Sunshine server at home or over your private network.",
    "supportUrl": SITE + "support.html", "marketingUrl": SITE})

# Screenshots: replaced only when this folder has some
sets = {s["attributes"]["screenshotDisplayType"]: s["id"] for s in get("appStoreVersionLocalizations/%s/appScreenshotSets" % local)["data"]}
for kind, folder in (("APP_IPHONE_67", "iphone"), ("APP_IPAD_PRO_3GEN_129", "ipad")):
    files = sorted(glob.glob(".github/appstore/screenshots/%s/*.png" % folder))
    if not files: continue
    if kind not in sets:
        made = send("POST", "appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": kind},
                    "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": local}}}}})
        if not made: continue
        sets[kind] = made["data"]["id"]
    old = {s["attributes"]["sourceFileChecksum"]: s["id"] for s in get("appScreenshotSets/%s/appScreenshots" % sets[kind])["data"]}
    images = {f: open(f, "rb").read() for f in files}
    if [hashlib.md5(i).hexdigest() for i in images.values()] == list(old):
        print("same screenshots", folder); continue
    for shot in old.values(): send("DELETE", "appScreenshots/" + shot)
    for name, image in images.items():
        made = send("POST", "appScreenshots", {"data": {"type": "appScreenshots", "attributes": {"fileName": os.path.basename(name), "fileSize": len(image)},
                    "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": sets[kind]}}}}})
        if not made: continue
        for op in made["data"]["attributes"]["uploadOperations"]:
            part = image[op["offset"]:op["offset"] + op["length"]]
            urllib.request.urlopen(urllib.request.Request(op["url"], method=op["method"], data=part, headers={h["name"]: h["value"] for h in op["requestHeaders"]}), timeout=60)
        patch("appScreenshots", made["data"]["id"], {"uploaded": True, "sourceFileChecksum": hashlib.md5(image).hexdigest()})

sys.exit("Not everything was saved" if failed else 0)
