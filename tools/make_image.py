"""Makes a picture with Google's Gemini image models (concept art, key art). Copied from Spoken Realms.

    python tools/make_image.py --out=path.png --prompt="..." [--model=gemini-3.1-flash-image]
                               [--aspect=1:1] [--size=1K|2K|4K] [--ref=picture.png ...] [--force]
    python tools/make_image.py --list          the image models this key can use
    python tools/make_image.py --check         one tiny text request: is the key working (billing, credit)?

--ref gives the model pictures to follow (a style sheet, a character to keep the same); repeat it for several.
An existing --out is left alone unless --force, since every picture costs money. An --out ending in .jpg is
always saved as a JPG (converted with Pillow if the model sends a PNG); otherwise the extension follows the model.
--prompt-file=path.txt reads the prompt from a file instead.
Reads the key from GEMINI_API_KEY (environment, or the Windows user environment) and never prints it. The key
travels in a header, not in the address. Prints the tokens the request used.
"""
import base64, json, mimetypes, os, sys, urllib.error, urllib.request

API = "https://generativelanguage.googleapis.com/v1beta"
DEFAULT_MODEL = "gemini-3.1-flash-image"
EXT = {"image/png": ".png", "image/jpeg": ".jpg", "image/webp": ".webp"}


def api_key() -> str:
    for n in ("GEMINI_API_KEY", "GOOGLE_API_KEY"):
        k = os.environ.get(n)
        if k:
            return k.strip()
        try:
            import winreg
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as h:
                k, _ = winreg.QueryValueEx(h, n)
                if k:
                    return str(k).strip()
        except (OSError, ImportError):
            pass
    sys.exit("No GEMINI_API_KEY found in the environment or Windows user environment.")


def call(path: str, body=None, timeout=300) -> dict:
    data = json.dumps(body).encode("utf-8") if body is not None else None
    req = urllib.request.Request(API + path, data=data, headers={"x-goog-api-key": api_key(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return json.loads(r.read())
    except urllib.error.HTTPError as e:
        text = e.read().decode("utf-8", "replace")
        try:
            err = json.loads(text).get("error", {})
            sys.exit("Gemini refused (HTTP %d, %s): %s" % (e.code, err.get("status", "?"), err.get("message", text[:300])))
        except ValueError:
            sys.exit("Gemini refused (HTTP %d): %s" % (e.code, text[:300]))


def make(prompt: str, out: str, model=DEFAULT_MODEL, aspect="1:1", size="", refs=(), force=False) -> str:
    """Writes one picture and returns the path it was saved to (the extension follows what the model sent)."""
    stem = os.path.splitext(out)[0]
    if not force:
        for ext in EXT.values():
            if os.path.exists(stem + ext):
                print("kept", stem + ext, "(already there; --force to remake)")
                return stem + ext
    parts = [{"text": prompt}]
    for ref in refs:
        mime = mimetypes.guess_type(ref)[0] or "image/png"
        with open(ref, "rb") as f:
            parts.append({"inlineData": {"mimeType": mime, "data": base64.b64encode(f.read()).decode("ascii")}})
    image_cfg = {"aspectRatio": aspect}
    if size:
        image_cfg["imageSize"] = size
    body = {"contents": [{"parts": parts}], "generationConfig": {"responseModalities": ["IMAGE"], "imageConfig": image_cfg}}
    d = call("/models/%s:generateContent" % model, body)
    cands = d.get("candidates") or []
    got = None
    said = []
    for p in (cands[0].get("content", {}).get("parts", []) if cands else []):
        if "inlineData" in p and got is None:
            got = p["inlineData"]
        elif "text" in p:
            said.append(p["text"])
    if got is None:
        why = cands[0].get("finishReason", "?") if cands else str(d.get("promptFeedback", "no candidates"))
        sys.exit("No picture came back (%s). %s" % (why, " ".join(said)[:300]))
    raw = base64.b64decode(got["data"])
    mime = got.get("mimeType", "image/png")
    want_jpg = out.lower().endswith((".jpg", ".jpeg"))
    path = out if want_jpg else stem + EXT.get(mime, ".png")
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    if want_jpg and mime != "image/jpeg":
        import io
        from PIL import Image
        Image.open(io.BytesIO(raw)).convert("RGB").save(path, "JPEG", quality=92)
    else:
        with open(path, "wb") as f:
            f.write(raw)
    u = d.get("usageMetadata", {})
    print("wrote %s  (%s, %d KB; tokens in %s, out %s)" % (path, model, os.path.getsize(path) // 1024,
          u.get("promptTokenCount", "?"), u.get("candidatesTokenCount", "?")))
    return path


def main():
    opts, refs = {}, []
    for a in sys.argv[1:]:
        if a.startswith("--ref="):
            refs.append(a[6:])
        elif a.startswith("--") and "=" in a:
            k, v = a[2:].split("=", 1)
            opts[k] = v
        elif a.startswith("--"):
            opts[a[2:]] = True
    if opts.get("list"):
        for m in call("/models?pageSize=200").get("models", []):
            if "image" in m["name"]:
                print(m["name"].replace("models/", ""), "-", m.get("displayName", ""))
        return
    if opts.get("check"):
        d = call("/models/gemini-3.5-flash-lite:generateContent",
                 {"contents": [{"parts": [{"text": "Say OK"}]}], "generationConfig": {"maxOutputTokens": 8}}, timeout=60)
        print("The key works." if d.get("candidates") else "Unexpected answer: %s" % str(d)[:200])
        return
    if opts.get("prompt-file"):
        with open(str(opts["prompt-file"]), encoding="utf-8") as f:
            opts["prompt"] = f.read().strip()
    if not opts.get("prompt") or not opts.get("out"):
        sys.exit(__doc__)
    make(str(opts["prompt"]), str(opts["out"]), str(opts.get("model", DEFAULT_MODEL)), str(opts.get("aspect", "1:1")),
         str(opts.get("size", "")), refs, bool(opts.get("force")))


if __name__ == "__main__":
    main()
