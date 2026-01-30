```md
# clawdbot Antigravity API Version Patch (macOS)

This repository provides a temporary patch script for fixing the following error when using `clawdbot` AGENT features through the Antigravity messenger gateway:

> **This version of Antigravity is no longer supported. Please update to receive the latest features!**

The Antigravity API server rejects requests if the `X-Goog-Api-Client` header contains deprecated values such as:

```txt
google-cloud-sdk vscode_cloudshelleditor/0.1
```

This patch updates clawdbot’s hardcoded headers to a modern supported format:

```txt
gl-node/${process.version} antigravity/<local Antigravity.app version>
```

---

## Features

- Automatically detects installed **Antigravity.app** version on macOS
- Works with **nvm-installed Node.js** and globally installed clawdbot
- Patches both clawdbot core and its `pi-ai` dependency
- Updates:
  - `X-Goog-Api-Client`
  - `User-Agent`
- Creates automatic backups before modifying any files
- Optionally restarts the clawdbot gateway after patching

---

## Requirements

- macOS 15+ (tested on macOS 15.1.1)
- Node.js installed via **nvm**
- `clawdbot` installed globally:

```bash
npm install -g clawdbot
```

- Antigravity.app installed in:

```txt
/Applications/Antigravity.app
```

---

## Usage

### 1. Clone this repository

```bash
git clone https://github.com/<yourname>/clawdbot-antigravity-patch.git
cd clawdbot-antigravity-patch
```

### 2. Run the patch

```bash
chmod +x patch.sh
./patch.sh
```

---

### Skip gateway restart

```bash
./patch.sh --no-restart
```

---

## What Files Are Patched?

The script modifies the following installed npm package files:

- `dist/infra/provider-usage.fetch.antigravity.js`
- `dist/commands/antigravity-oauth.js`
- `node_modules/@mariozechner/pi-ai/dist/providers/google-gemini-cli.js`
- `node_modules/@mariozechner/pi-ai/dist/utils/oauth/google-antigravity.js`

---

## Backup Location

Before patching, backups are saved automatically to:

```txt
~/.clawdbot/patch-backups/antigravity-YYYYMMDD-HHMMSS/
```

You can restore files manually if needed.

---

## Verification

After running the patch, confirm the header has been updated:

```bash
grep "X-Goog-Api-Client" $(npm root -g)/clawdbot/dist/infra/provider-usage.fetch.antigravity.js
```

Expected output:

```js
"X-Goog-Api-Client": "gl-node/${process.version.replace(/^v/, '')} antigravity/1.15.8"
```

---

## Important Notes

This is a **temporary workaround**.

Running:

```bash
npm update -g clawdbot
```

may overwrite patched files.

A permanent fix should be released upstream by the clawdbot maintainers.

---

## Permanent Solution

The proper long-term fix is for the clawdbot package to stop shipping deprecated client headers and dynamically generate the correct `X-Goog-Api-Client` value.

Consider reporting this issue upstream.

---

## License

MIT License

---

## Disclaimer

This patch directly modifies installed npm package files.  
Use at your own risk.
```