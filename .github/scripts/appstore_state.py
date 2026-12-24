"""Shows how far the App Store listing is. Read-only, and prints no contact details."""
import sys
sys.argv = sys.argv[:1]
exec(open(".github/scripts/appstore_status.py").read().split("def uploads()")[0])

def attrs(path, **params):
    data = get(path, **params).get("data")
    return data if isinstance(data, list) else [data] if data else []

print("app:", {k: app["attributes"].get(k) for k in ("primaryLocale", "contentRightsDeclaration", "sku")})
for info in attrs("apps/%s/appInfos" % app["id"]):
    print("info:", info["attributes"].get("state"), info["attributes"].get("appStoreAgeRating"))
    for name in ("primaryCategory", "secondaryCategory"):
        print("  ", name, [c["id"] for c in attrs("appInfos/%s/%s" % (info["id"], name))])
    for l in attrs("appInfos/%s/appInfoLocalizations" % info["id"]):
        print("  ", l["attributes"])
    for a in attrs("appInfos/%s/ageRatingDeclaration" % info["id"]):
        print("   age: %d answered, not answered:" % sum(x is not None for x in a["attributes"].values()), [k for k, x in a["attributes"].items() if x is None])
for v in attrs("apps/%s/appStoreVersions" % app["id"]):
    a = v["attributes"]
    print("version:", a["platform"], a["versionString"], a.get("appVersionState"), a.get("copyright"), a.get("releaseType"))
    for l in attrs("appStoreVersions/%s/appStoreVersionLocalizations" % v["id"]):
        print("  ", {k: (x[:60] if isinstance(x, str) else x) for k, x in l["attributes"].items()})
        for s in attrs("appStoreVersionLocalizations/%s/appScreenshotSets" % l["id"]):
            print("   shots:", s["attributes"]["screenshotDisplayType"], len(attrs("appScreenshotSets/%s/appScreenshots" % s["id"])))
    for r in attrs("appStoreVersions/%s/appStoreReviewDetail" % v["id"]):
        print("   review:", {k: bool(x) for k, x in r["attributes"].items()})
    print("   build:", [b["attributes"]["version"] for b in attrs("appStoreVersions/%s/build" % v["id"])])
print("price:", [p["id"] and "set" for p in attrs("apps/%s/appPriceSchedule" % app["id"])])
print("availability:", [p["attributes"] for p in attrs("apps/%s/appAvailabilityV2" % app["id"])])
