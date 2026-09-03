# Visual Forge

Visual Forge is a native SwiftUI image-generation workbench for macOS. It submits text-to-image jobs to Atlas Cloud, follows the asynchronous prediction until it finishes, downloads the original output, and keeps a searchable local recipe library.

The visual system comes directly from the supplied logo: near-black forged metal, violet-to-electric-blue structural accents, and a hot orange action color reserved for generation.

## What is included

- Atlas Cloud's documented `generateImage` and prediction flow
- Provider URL and endpoint configuration for compatible cloud backends
- API key storage in macOS Keychain
- Capability-aware model presets plus a Custom model mode
- Unified Seedream v5.0 Pro preset that automatically routes to text-to-image without references or `bytedance/seedream-v5.0-pro/edit` when references are attached
- Local-file and URL reference stacks with 1–10 JPEG, PNG, WEBP, BMP, TIFF, GIF, HEIC, or HEIF images
- Non-destructive reference markup with rectangles, circles, freehand strokes, color choices, optional automatic numbering, and select-to-move/resize controls
- Seedream controls for all documented inputs: 13 sizes, JPEG/PNG, opaque/transparent edit backgrounds, deep thinking, prompt optimization, and URL/Base64 output
- Generic model ID, optional canvas, negative prompt, seed, and additional JSON for custom endpoints
- Automatic polling, cancellation, timeout, and clear provider errors
- Local image downloads plus adjacent JSON recipe metadata
- Searchable generation history and Finder integration
- Native `.app` packaging with the supplied logo as the app icon

## Run from source

Requirements: macOS 14 or newer and the Swift 6 command-line tools.

```sh
swift run
```

Open **Connections**, paste an Atlas Cloud API key, review the endpoint and output folder, then choose **Save connection**. The API key is written to Keychain; it is not saved in preferences or source files.

Atlas Cloud defaults:

- Base URL: `https://api.atlascloud.ai`
- Generate: `POST /api/v1/model/generateImage`
- Poll: `GET /api/v1/model/prediction/{id}`
- Default preset: `bytedance/seedream-v5.0-pro/text-to-image`

The Seedream v5.0 Pro preset submits the model's documented defaults explicitly and saves either URL-based or Base64 output as a normal local image. With no references it calls `bytedance/seedream-v5.0-pro/text-to-image`; adding any reference switches the request to `bytedance/seedream-v5.0-pro/edit`. Local references are encoded as Base64 data URLs only for submission, while lightweight file references are kept in recipe metadata. Preset-owned parameters take precedence over duplicate keys in Additional JSON. Switch to **Custom model** to enter another Atlas model ID and use generic controls while a dedicated preset is not yet available.

## Build the macOS app

```sh
chmod +x scripts/build-app.sh
./scripts/build-app.sh
```

The packaged app is written to `build/Visual Forge.app` and receives an ad-hoc local signature. A clean distributable archive is written to `build/Visual Forge-macOS.zip`; extract that archive and move the app to `/Applications` like any other Mac app.

Run the provider response, request validation, and filename checks with:

```sh
chmod +x scripts/check-core.sh
./scripts/check-core.sh
```

## Local data

- Images: `~/Pictures/Visual Forge` by default, or the folder chosen in Connections
- Recipe metadata: a `.json` file beside each generated image
- Marked reference copies: a `Marked References` folder inside the configured image output folder
- Library index: `~/Library/Application Support/Visual Forge/library.json`
- API key: macOS Keychain item `com.visualforge.macos`

## API reference

[Atlas Cloud image-generation documentation](https://www.atlascloud.ai/docs/en/models/image)
