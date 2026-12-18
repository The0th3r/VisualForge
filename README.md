# Visual Forge

Visual Forge is a native SwiftUI image-generation workbench for macOS. It submits text-to-image jobs to Atlas Cloud, follows the asynchronous prediction until it finishes, downloads the original output, and keeps a searchable local recipe library.

The visual system comes directly from the supplied logo: near-black forged metal, violet-to-electric-blue structural accents, and a hot orange action color reserved for generation.

## What is included

- Atlas Cloud's documented `generateImage` and prediction flow
- Provider URL and endpoint configuration for compatible cloud backends
- API key storage in macOS Keychain
- Capability-aware model presets plus a Custom model mode
- Seedream 5.5 automatically switches from generation to editing with 1–10 references. Choose from 32 sizes across eight aspect ratios. Background options include Auto, Transparent (PNG) and Opaque. Edits use the selected size, so match the input ratio to preserve framing.
- Unified Seedream v5.0 Pro preset that automatically routes to text-to-image without references or `bytedance/seedream-v5.0-pro/edit` when references are attached
- Local-file and URL reference stacks with 1–10 JPEG, PNG, WEBP, BMP, TIFF, GIF, HEIC, or HEIF images
- Non-destructive reference markup with rectangles, circles, freehand strokes, color choices, optional automatic numbering, and select-to-move/resize controls
- Seedream controls for all documented inputs: 13 sizes, JPEG/PNG, opaque/transparent edit backgrounds, deep thinking, prompt optimization, and URL/Base64 output
- Generic model ID, optional canvas, negative prompt, seed, and additional JSON for custom endpoints
- Fixed/random seed controls, copyable request and provider-reported seeds, and fixed-seed recipe reuse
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

## Queue and comparison

Forge, Characters, Chat and Upscale share a first-in, first-out queue. Open **Queue** in the sidebar to pause after the current request, resume, remove a waiting request or cancel the active one. You can pause before submitting to stage a batch. Each job retains its prompt, settings, provider configuration, in-memory credential and reference paths. Keep the referenced files available. Removing your key cancels waiting requests. One turn at a time can be pending in a particular chat.

Keep Visual Forge open. On relaunch, waiting jobs are marked cancelled and interrupted jobs are marked failed. Nothing is resubmitted automatically. Once submitted, a job may still be billed even if you stop local tracking.

Use **Compare** in Library details, Chat or the character preview. Drag the divider to reveal the before and after images. Zoom and drag to inspect both together. Choose a different local source or any library output as the before image. Each image fits the same frame and keeps its aspect ratio.

## Reference shortcuts and Favorites

Drop local image files onto the reference area in Forge or a character generation step. Drag a Library image onto Forge or Characters in the sidebar to append it to the current draft. From Identity, a completed character opens Portrait. Drag a generated image to Finder to export it.

Drag a reference onto another to reorder, or right-click to move it to the first editable slot. Remove an active mask or markup layer before changing its primary image. Required character views and the dossier layout keep their positions. Reference labels update automatically. Check any numbers you typed into your own prompt after reordering.

Click a local reference or output and press Space for Quick Look or Command-C to copy. Command-V in Forge or a character generation step accepts image files and screenshots. Pasted bitmap images are stored as PNGs in **Pasted References** inside the output folder. Removing a reference leaves the file available for earlier recipes.

Star an image in Library, the picker or Character Creator. Open a Library batch and select an output to star it individually. **Favorites** in Library and the picker filters by image and works with search.

## Characters and prompts

Starting at Portrait, use **Add references → Library** or **Files**. Each step remembers its own local paths. Keep those files available. Use the displayed numbers in Direction to assign roles, for example “Use reference 2 for the jacket fabric.” Approved images come first. The model limit includes all required images.

For a one-request sheet, approve Portrait, Full body and Turnaround, then choose **Character reference → Layout → Cinematic Dossier**. This defaults to GPT Image 2.6 Sunburst at xHigh and 3840 × 2160. Check model settings before submitting. Extra images follow the three approvals, with the monochrome guide always last. Standard and dossier layouts share the step’s added images but keep separate directions and model settings. The model draws all text and panels, so review spelling and details before export.

Open Characters with Command-5 and choose New character. Enter a name, concept or appearance, wardrobe and style. Generate a portrait and select Use this image. The full-body step uses the chosen portrait. Turnaround and Scene use both approved references. Review the full prompt before each paid generation. Previous attempts remain in Library when an approval changes. Removing a profile keeps its generated images. Deleting a reference in Library requires choosing a replacement.

Use **Hair**, **Head** and **Body** in Identity for separate descriptions. Under **Prompt sections**, each step remembers which fields to send. Portrait and Avatar default to Hair and Head. Full body and Turnaround default to Body and use the approved references for facial details. Concept can be switched off if it repeats descriptions. Existing Combined appearance text is preserved and included by default until all three new fields are filled. Reset sections restores defaults for just that step. Check Full prompt before generating.

**Edit image** below a character result opens a separate edit draft for the selected batch image. Enter only the desired change. Use Add markings or Mark or mask to draw directly on a copy or select a supported separate layer. Nano Banana 3 supports a mask. GPT Image 2.6 Flare and Sunburst support a mask or markup layer. Changing models clears separate layers. Edits save as new attempts at the same step. Choose Use this image to change the approved reference.

Open **Consistency locks** on a character generation step to indicate which traits should carry over. Choices are saved per character. Some controls are omitted where a sheet needs multiple poses or expressions. Unlocking clothing omits the dedicated wardrobe field. Text already in Concept, Appearance or your own Direction is preserved. Custom facial locks can add the approved portrait as a second reference for wider shots. Check the reference thumbnails and full prompt before submitting. Locks guide the model and cannot guarantee identical features.

Expand **Model settings** below the model picker in any generation step. Each character remembers settings separately for each step and model. Reset settings for this step restores the current model’s defaults for that step. Sprite sheets keep a transparent PNG background and a canvas matched to the grid. For batches, use the numbered picker above the preview to choose an image before approving, editing in Chat or exporting to Marinara.

Profiles and saved prompt presets are stored locally in app preferences. In Forge or Chat, use Prompt presets to append a starter direction or save a named prompt. Edit the inserted text before sending.

## Marinara export

In Characters, select a full-body result for Avatar or Sprites. Select a Turnaround for Character reference. Each generation uses that approved image and your character description. The default style is photorealistic. The full prompt is editable through Direction and the profile fields.

Sprites offers portrait expressions, full-body poses and full-body expressions in 1×1, 2×3, 3×3, 3×4 and 4×4 grids. Edit labels in reading order to match an existing expression set. Talking head creates a 3×1 strip for one of 29 expressions, with base, blink and talk pictures. Previous sheets restores a saved layout and labels. Sprite models are Seedream 5.5, Nano Banana 3, GPT Image 2.6 Flare and Sunburst. Check the preview for misaligned subjects or incorrect expressions. Export rejects opaque or empty cells.

Start Marinara on this Mac, choose Review & export to Marinara, select Character or Persona, enter its ID and check the local port (default 7860). Confirm the destination name and ID. This requires local API access without an interactive login. Avatar replaces the current picture. Character reference adds a gallery image and enables it as the active reference. Sprites upload individually into the default folder. Full-body labels get the full_ prefix automatically. Matching sprites are protected unless replacement is enabled. If a batch stops, earlier uploads remain saved. Refresh Marinara after export.

## Editing library images in Forge

Open a Library image, choose the output if it belongs to a batch, and click **Edit in Forge**. The same action is available by right-clicking a library card. Forge opens a blank edit prompt with the selected image as its only reference and matches its dimensions where supported. It uses the original model when it supports editing, otherwise the current edit-capable model or Seedream 5.5. **Restore previous Forge draft** brings back the last displaced draft during this session. **Reuse recipe** still loads the original prompt and inputs.

To add images to an existing draft, choose **Library…** under **Reference images** on an edit-capable model. Search by prompt, character, model or filename. Select individual images in the desired order, then click **Add references**. References point to the original local files. Selecting images does not submit a request.

## Image chat

Open Chat with Command-4. Send a description with Command-Return, attach a local image, or choose Edit in Chat from the Library. Chat starts with Seedream 5.5 and offers presets that support both generation and editing. Each send starts one provider request using the current instruction and the displayed image. Earlier text stays local. Normal model charges apply.

Expand **Model settings** in Chat to adjust the selected model’s output, quality, image count, seed and other supported options. Edits default to **Match source image**. Seedream and GPT Image choose the closest supported canvas, prioritizing aspect ratio. Grok and Nano Banana use automatic aspect ratio and the nearest resolution tier by pixel area. Wan only offers resolution tiers. Turn matching off to choose dimensions manually. Higher resolutions and extra images may cost more. Chat remembers settings separately by model and by text or edit mode, and restores submitted settings from History.

The first image of the latest successful result becomes the next input. For a batch, select a numbered result and choose Edit this image to use another output. Select Edit this image on an earlier result to continue from it, or remove the attachment to start a new image. Use History to resume saved conversations. Each turn is a Library record, so deleting a record removes that turn and its generated files. Unsent drafts last only for the current session.

## Image tools

- Wan 2.7 supports seeded text and edit requests, up to nine inputs and four outputs. The optional text palette takes comma-separated hex colors with whole percentages totaling 100, for example '#FF8833 50, #442299 30, #2244FF 20'.
- Z-Image Turbo offers seeded text generation, width and height controls and optional prompt rewriting.
- Nano Banana 3 supports 14 references, search options and native 1K/2K or upscaled 4K/8K output. GPT Image 2.6 Flare and Sunburst both offer 16 references, quality and complexity controls, and PNG, JPEG or WebP stills.
- Open the pencil on the first reference and select Mask. Draw filled rectangles, ellipses or freehand strokes over the region to edit. Nano Banana uses a white-on-black PNG. GPT Image uses transparent edit regions or a separate transparent markup layer. Saving a new layer replaces the previous one in the draft. Keep the saved PNG and original available for recipe reuse.
- In Library, open a result or right-click and choose Upscale. Pick a batch image, adjust Topaz Standard V2 settings, then choose Upload and upscale. This sends the file to the configured provider's uploadMedia endpoint and uses its temporary URL for the billed upscale. Face enhancement starts off. Results are saved as new entries.

## Seed controls

For custom models that accept `seed`, choose **Fixed** to enter a seed or **Random** to generate a fresh seed for each request. The dice button chooses a new fixed value. Random seeds use the range 0–2147483647; fixed values must be nonnegative integers within the model's accepted range and JSON's exact integer range (up to 9007199254740991). **Model default** omits the seed parameter. The seed UI takes precedence over `seed` in Additional JSON.

The exact request seed is saved in the library and in JSON metadata beside every output image. Copy it from the preview or the Library's image details. Provider-reported request/per-image seeds are also retained when present. **Reuse recipe** restores the first image's reported seed (or the request seed) in Fixed mode. A batch request seed is labeled separately from per-image seeds; reproducibility depends on the provider, model, and all generation settings.

Atlas Cloud's Seedream 5.5, Seedream v5.0 Pro and Grok Imagine Image 2.0 presets show seed control as unavailable on both text and edit routes. Older images without a recorded or reported seed show **Unavailable**.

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
- Character images and recipes go under Characters/<character name>/ in that folder. Renaming a profile affects future saves only. Profiles sharing a name get numbered folders while their records remain in the Library.
- Recipe metadata: a `.json` file beside each generated image
- Marked reference copies: a `Marked References` folder inside the configured image output folder
- Library index: `~/Library/Application Support/Visual Forge/library.json`
- API key: macOS Keychain item `com.visualforge.macos`

## API reference

[Atlas Cloud image-generation documentation](https://www.atlascloud.ai/docs/en/models/image)

## Local Codex connection

Enable **Connections → Local MCP access** in Visual Forge. While enabled, processes running under your macOS account can read character identities and image paths, change profiles, prepare prompts, select references and request reviews. Disable the switch to disconnect. The socket lives in a private folder under Application Support and uses no TCP port. Keep Visual Forge open. The Python adapter requires Python 3.9 or later.

Register the installed adapter once, then start a fresh Codex session.

```sh
codex mcp add visual_forge -- /usr/bin/python3 -I "$HOME/Applications/Visual Forge.app/Contents/Resources/visualforge_mcp.py"
```

Use list_characters to find profile IDs and get_character to inspect approved references and generated images. create_character and update_character save directly. import_card accepts absolute paths to JSON or PNG cards with chara or ccv3 text metadata. It maps fields locally, skips system prompts and greetings, and accepts curated overrides. Review imported text before generation. Unstructured cards may need manual separation of appearance and clothing.

prepare_generation saves the shot settings and previews the assembled prompt. generate_image asks for confirmation inside Visual Forge before a paid request. approve_image selects a completed reference. Both approve_image and export_marinara accept an optional one-based output number for batches. export_marinara opens the destination and crop review for a character or persona. Complete the upload in Visual Forge. The adapter never receives your Atlas key.

Run scripts/check-mcp.sh for the isolated transport and profile checks. Remove the Codex registration with `codex mcp remove visual_forge`.
