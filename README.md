# Visual Forge

Visual Forge is a native SwiftUI image-generation workbench for macOS. It submits text-to-image jobs to Atlas Cloud, follows the asynchronous prediction until it finishes, downloads the original output, and keeps a searchable local recipe library.

The visual system comes directly from the supplied logo: near-black forged metal, violet-to-electric-blue structural accents, and a hot orange action color reserved for generation.

## What is included

- Atlas Cloud's documented `generateImage` and prediction flow
- Provider URL and endpoint configuration for compatible cloud backends
- API key storage in macOS Keychain
- Prompt, negative prompt, model ID, optional canvas, seed, and model-specific JSON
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
- Model: `seedream-3.0`

The first request uses only `model` and `prompt` unless optional controls are enabled. Atlas Cloud models can have different parameter schemas, so model-specific values can be supplied as a JSON object in the advanced section.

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
- Library index: `~/Library/Application Support/Visual Forge/library.json`
- API key: macOS Keychain item `com.visualforge.macos`

## API reference

[Atlas Cloud image-generation documentation](https://www.atlascloud.ai/docs/en/models/image)
