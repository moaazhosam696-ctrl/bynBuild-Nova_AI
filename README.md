# AI Chat Glass

An Android AI chat client built with Flutter for OpenAI-compatible APIs, with a glass-style UI in Arabic and English.

## Features

- Multiple providers: OpenRouter, OpenAI, Groq, Gemini, Cerebras, Numes, Arena, Ollama and more.
- Multiple API keys with switching between them.
- Local GGUF models running on the phone via llama.cpp.
- AI agent for web browsing, file management and phone actions.
- Linux environment via proot, no root required.
- Plugins such as GitHub, Vercel, Netlify and Cloudflare.
- Automatic replies to individual WhatsApp chats through notifications.
- Voice commands, image analysis and PDF creation.
- Optional Google Sign-In.

## Building

The app is built with GitHub Actions (`.github/workflows/build.yml`):

1. In **Settings → Secrets and variables → Actions**, add the secret `KEYSTORE_BASE64` (your signing keystore, base64 encoded).
2. Push your code, or run **Build APK** from the **Actions** tab.
3. Download the APK from the run artifacts.

Releases are published from the `main` branch or from `v*` tags. A tag containing `beta` is published as a pre-release.

## Optional setup

**Google Sign-In:** in Google Cloud, create an Android OAuth client with the package name `com.aichat.ai_chat` and the SHA-1 fingerprint of your signing key.

**Users backend (Cloudflare Workers + D1):**

1. Add the secrets `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID` and `ADMIN_KEY`.
2. Run **Deploy users backend**.
3. Add the server URL as a repository variable named `BACKEND_URL`.

## Project structure

| Folder | Contents |
|---|---|
| `lib/` | Flutter code |
| `native/` | Native Kotlin code |
| `backend/` | Cloudflare Worker and D1 schema |
| `colab/` | Colab notebook for a model server |
| `test/` | Tests |

## Privacy

- Your messages are sent to the model provider you choose, unless you use a local model.
- With auto reply enabled, the WhatsApp messages being replied to are sent to that provider.
- API keys are currently stored on the device **without encryption**.

## License

All rights reserved © 2026 Moaz Maklad. See [LICENSE](LICENSE).
