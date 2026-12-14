# Godot → Babylon.js: Development Guide

## Goal

Use the **Godot editor** (scene tree, 2D/3D viewports, inspector, Script slot) to
build games that run on **Babylon.js** in the browser.

Why: Godot's web export ships the whole engine as a large WebAssembly file that
is slow to download and start. A Babylon page only ships the parts of Babylon it
imports, plus the scene and game code. (Step 1 of the roadmap proves this with
numbers before anything else is built.)

godot-babylon is a **general-purpose tool**. A simple box playground comes first,
then **Omni Fighters** (a 2.5D platform fighter, `~/projects/omni-fighters`) is
the first real game, and it decides what gets built next.

---

## Rules

1. **Godot is only the editor. Babylon is the engine.** Godot physics, animation
   playback and GDScript do not run in the game. Godot APIs and GDScript habits
   must not shape the TypeScript: game code is written the way a Babylon
   developer would write it.
2. **No helpers, wrappers, base classes or framework APIs** in game or runtime
   code unless the project owner explicitly asks for one. Use Babylon's native
   mechanisms. If some glue looks unavoidable, ask; do not add it.
   - Allowed exceptions so far: the `@editable` decorator (a no-op).
3. **Editor and build tooling is fine** (Godot plugin, script-language support,
   the metadata tool), because none of it ships in the game.
4. **Build features only when the playground or a game needs them.**

---

## How it will work

```
Godot editor                              Tooling                                 Browser (Vite + Babylon)
────────────                              ───────                                 ────────────────────────
Scene edit / save  ──────────────────▶    exporter.gd  ─────────────────▶         generated/<scene>.scene.ts
                                          (Babylon calls only)                    │ creates nodes, attaches scripts
Script slot on a node ◀── .ts language    plugin registers .ts/.js as a                 │
Inspector fields      ◀── scripts.meta.json   Godot script language                │
                                          ▲                                       ▼
*.ts scripts ──────────────────────────▶  meta tool (TS compiler API)             main.ts: create(scene), render loop
                                          reads classes + @editable fields
.tres Resources / Input Map / .res assets ▶ exporter ──▶ JSON / input-map JSON / baked .glb
```

1. You attach `Spin.ts` to a node through Godot's **Script slot**, like a GDScript.
2. The meta tool reads your `.ts` files and lists each class's `@editable` fields
   and defaults in `scripts.meta.json`. The inspector shows those fields per node.
3. On edit/save, the exporter writes `<scene>.scene.ts`: plain Babylon calls that
   build the nodes and attach scripts with the values from the inspector.
4. Vite sees the change and does a **full page reload**.

---

## Writing a script

A script implements Babylon's own `Behavior` interface. Timing comes from Babylon
observables. There is no `_ready`/`_process` and no base class.

```ts
// res://props/Spin.ts — attached to a node via Godot's Script slot
import { Behavior, Observer, Scene, Space, Axis, TransformNode } from "@babylonjs/core";
import { editable } from "../editable";

export default class Spin implements Behavior<TransformNode> {
  name = "Spin";
  @editable speed = 1;               // shows in Godot's inspector

  private obs?: Observer<Scene>;

  init() {}
  attach(node: TransformNode) {
    const scene = node.getScene();
    this.obs = scene.onBeforeRenderObservable.add(() => {
      const dt = scene.getEngine().getDeltaTime() / 1000;
      node.rotate(Axis.Y, this.speed * dt, Space.LOCAL);
    });
  }
  detach() { this.obs?.remove(); }
}
```

- **Language:** TypeScript; plain `.js` is allowed too.
- **Location:** anywhere in the project, next to the scenes that use it.
- **`@editable`:** a no-op decorator (one-line file). It exists only so the meta
  tool can find the field. The runtime value is set by the generated scene file.
- **Fixed-step gameplay:** create the engine with
  `{ deterministicLockstep: true, lockstepMaxSteps: 4 }` and use
  `scene.onBeforeStepObservable`. The step size is the physics engine's time
  step, or 1/60 s without physics; it is configurable, not fixed at 60.

---

## What the exporter writes

| Godot source | Output | How the game uses it |
|---|---|---|
| `.tscn` scene | `<scene>.scene.ts`: Babylon calls only; `node.addBehavior(Object.assign(new Spin(), { speed: 1.5 }))` for scripts; plain asset URLs | Call its exported function to create it. Call again to spawn another copy. `dispose()` to remove. `import()` to load on demand. Change level = dispose + create the next. |
| `.tres` Resource | plain JSON | `import jab from "./jab.tres.json"`; type it with your own `interface` if wanted |
| Input Map (`project.godot`) | JSON data: action → keys / gamepad buttons | Read it yourself with Babylon's `DeviceSourceManager` |
| `.res` meshes, skeletons, animation libraries | `.glb`, baked with Godot's `GLTFDocument` | Loaded from the generated scene with Babylon's glTF loader |
| Colliders / bodies / Area3D | Havok shapes and bodies in the generated scene | Movement code written with Babylon physics, no `move_and_slide` port |
| Control nodes | Babylon GUI JSON (`AdvancedDynamicTexture.parseSerializedObject`) | HTML/CSS output is a later option, chosen per UI root |
| `.gdshader` | not converted | Ported by hand to Babylon `ShaderMaterial` |
| `@tool` / editor GDScript | not converted | Stays as editor-only GDScript |

The main scene is read from `project.godot` (`run/main_scene`).

---

## Current state (before the roadmap)

What exists today, and what changes:

| Today | Fate |
|---|---|
| `addons/babylon_export/exporter.gd` writes `<scene>.scene.js` with `build(scene, { assetBase })` → `{ root, nodes }` | Becomes `.scene.ts`, Babylon calls only, no `url()`/`assetBase` |
| `import * as BABYLON from "@babylonjs/core"` in generated code and scripts | Switch to named imports so unused Babylon code can be dropped from the build |
| `behaviors/` folder, `behavior` + `props` metadata, `behaviors.js` registry | Removed; replaced by Script slot + `@editable` |
| `web/src/runtime.js` (`attachBehaviors`, `update(dt)` loop) | Deleted |
| `main.js` fallback `ArcRotateCamera`, hard-coded `main.scene.js` import | Deleted; main scene comes from `project.godot` |
| No git, no tests | Step 0 |

The conversion tables below describe the existing exporter and stay valid.

### Structure
| Godot | Babylon |
|---|---|
| Node3D | `TransformNode` with `position`, `rotationQuaternion`, `scaling` |
| Parent/child | `child.parent = parent` |
| `visible = false` | `node.setEnabled(false)` |
| Unsupported node types | empty `TransformNode` (keeps hierarchy and paths) |

### Meshes and materials
| Godot | Babylon |
|---|---|
| BoxMesh / SphereMesh / CapsuleMesh / CylinderMesh / TorusMesh | `MeshBuilder.CreateBox/Sphere/Capsule/Cylinder/Torus` |
| PlaneMesh (FACE_Y) | `MeshBuilder.CreateGround` |
| QuadMesh / PlaneMesh FACE_Z | `MeshBuilder.CreatePlane` (double-sided) |
| Instanced `.glb` / `.gltf` scene | `SceneLoader.LoadAssetContainerAsync`, parented under a TransformNode |
| StandardMaterial3D | `PBRMaterial`: albedoColor/Texture, metallic, roughness, emissive, alpha, unlit, backFaceCulling. De-duplicated. |

### Cameras, lights, environment
| Godot | Babylon |
|---|---|
| Camera3D | `FreeCamera`: fov (vertical, or horizontal when KEEP_WIDTH), minZ/maxZ, orthographic; `current` → `scene.activeCamera` |
| DirectionalLight3D | `DirectionalLight` (direction = node's −Z) |
| OmniLight3D | `PointLight` + `range` |
| SpotLight3D | `SpotLight` (angle = 2 × spot_angle, radians) + `range` |
| WorldEnvironment BG_COLOR | `scene.clearColor` |
| WorldEnvironment ambient color | `HemisphericLight("ambient")` |

### 2D
| Godot | Babylon |
|---|---|
| Node2D | `TransformNode` on the z = 0 plane |
| Sprite2D | textured `CreatePlane` (unlit StandardMaterial), honoring centered, offset, flip_h/v, modulate alpha |
| Draw order | `mesh.alphaIndex = z_index * 100000 + tree order` |
| Camera2D | orthographic `FreeCamera` at z = 1000, 1 unit = 1 px ÷ zoom. A `current` Camera3D wins. |

---

## Conventions

- **Coordinates:** generated scenes set `scene.useRightHandedSystem = true`, so
  Godot 3D coordinates carry over 1:1 (Y-up, −Z forward).
- **2D:** Godot is Y-down, Babylon is Y-up: the exporter writes `y → −y` and
  `rotation → −rotation`. 1 world unit = 1 pixel.
- **Colors:** material and light colors are converted sRGB → linear; `clearColor` stays sRGB.
- **Never edit generated files.** They are overwritten.

## Implementation notes and gotchas

- **Edit detection:** `EditorUndoRedoManager.history_changed` fires on new edits;
  `version_changed` only on undo/redo. The plugin listens to both, plus
  `scene_changed` and `scene_saved`, debounced 0.4 s.
- **No redundant writes:** identical output is not rewritten, so Vite doesn't reload for nothing.
- **Unsaved scenes** (no `scene_file_path`) are skipped.
- **glTF loader import** uses `@babylonjs/loaders/glTF/index.js` (works in Vite and Node).
- **Scripts live outside `web/`**, so `vite.config.js` needs aliases and `server.fs.allow: [godotRoot]`.
- **Warnings** for anything not converted go into a comment header in the
  generated file and into Godot's Output panel.
- **Testing:** the exporter has no editor dependencies, so it runs headless
  (`godot --headless -s test.gd`); run the output with Babylon's `NullEngine` in
  Node. NullEngine reports `getDeltaTime() = 0`.

---

## Roadmap

Each step lists when it is done.

**0. Foundation.** `git init`; a headless test that exports `main.tscn` and runs
it under `NullEngine`, checking node names, hierarchy and transforms; one command
runs it; CI runs it.
*Done when:* an exporter change that breaks the scene fails the test.
**Status: done** (CI deferred until the repo is on GitHub). Run `cd web && npm test`:
`tests/export_scene.gd` exports `main.tscn` headless to `web/test/.out/`, then
`web/test/main.scene.test.mjs` loads it in `NullEngine` and checks it.

**1. Size check.** Named imports everywhere; plain asset URLs; production build
copies referenced assets; measure the starter scene's download size (gzipped)
and time to first frame. Compare with the existing Omni Fighters Godot web build.
*Done when:* the numbers are written here. If Babylon isn't clearly smaller and
faster, revisit the plan before going further.

**2. Scripts in the Script slot.**
- 2a. Meta tool (Node, TypeScript compiler API) → `scripts.meta.json`: class
  name, expected node type, `@editable` fields with types and defaults.
- 2b. Experiment, about one day: register `.ts`/`.js` as a script language from
  the **GDScript plugin** (`Engine.register_script_language`,
  `ScriptLanguageExtension`, `ScriptExtension`, `ResourceFormatLoader`).
  Must survive an editor restart and scenes that load at startup.
- 2c. If 2b fails: a minimal **C++ GDExtension (godot-cpp)** for the script
  language only; everything else stays in the GDScript plugin. Linux first.
- 2d. Exporter writes `.scene.ts` with `addBehavior`; delete `behaviors/`,
  `runtime.js`, `props`/`behavior` metadata.
*Done when:* `Spin.ts` sits in a node's Script slot, `speed` is editable in the
inspector, and the browser spins at that speed.

**3. Scenes, data, input.** One generated file per `.tscn` (create/spawn by
calling it); main scene from `project.godot`; `.tres` → JSON; Input Map → JSON.

**4. Box playground.** Built in small stages:
1. A box with `Spin.ts`; changing `speed` in the inspector changes the browser.
2. Arrow keys move the box, using the exported Input Map data.
3. Havok floor and gravity; the box falls, lands and can jump.
4. A key spawns more boxes (calling the generated scene again); they pile up.
5. A Babylon GUI label counting boxes, made from a Godot `Label`.

**5. Omni Fighters vertical slice**, on a new branch of the omni-fighters repo,
with godot-babylon as an addon + npm package. Skydeck, Hero vs Zero, 2-player
local, light/heavy attacks, hit-stop, HUD damage %, no menus. Build what it
needs as it needs it: `.res` → `.glb` baking, Havok character movement and
hitboxes at a fixed step, Babylon GUI HUD, hand-ported shaders, split-body
animation. Compare size, load time and feel with the Godot web build.

**6. After the slice.** HTML/CSS UI option, shadows, the rest of Omni Fighters,
custom Babylon nodes for Babylon-only features when needed, optional in-editor
preview (Godot CEF).

---

## Decisions log

| Option | Decision | Why |
|---|---|---|
| Godot web export | Rejected | Large, slow to load; the reason this project exists |
| GodotJS (JS scripting in Godot) | Rejected | JS still calls Godot APIs inside Godot; bigger web build; custom engine build |
| Transpiling GDScript → JS | Rejected | Every Godot API would need a JS reimplementation. Port scripts by hand. |
| Godot-style JS API (`_ready`, `get_node`, snake_case, `NodeScript` base class) | Rejected | Godot is only the editor; code is native Babylon |
| Helpers / wrappers (`loadScene`, `changeScene`, `input.isPressed`, `load(.tres)`, `runtime.js`, `url()`) | Rejected | No framework code unless explicitly asked for |
| Script shape | Babylon `Behavior` interface | Babylon's own way to attach logic; `detach()` on dispose for free |
| Marking inspector fields | `@editable` no-op decorator | Explicitly allowed; `export` is a reserved word |
| Language | TypeScript, JS allowed | Babylon is TS; exact types and autocomplete |
| Scene output | Generated `.scene.ts`, Babylon calls only | Attaches scripts and Havok with no glue code; `.babylon` JSON can't store scripts or Havok bodies |
| Attaching scripts | Godot's real Script slot | Seamless Godot experience. Try GDScript-only first, C++ godot-cpp fallback (Rust gdext has less prior work for script languages) |
| All tooling in one C++ extension | Rejected | Every exporter change would need recompiling for three OSes |
| Exported-field metadata | Node tool using the TS compiler API | Parses TS properly; keeps any native code tiny |
| Babylon coverage | All of Babylon in code from day one; editor nodes for Babylon-only features when needed | Editor coverage of every class would never finish |
| UI | Babylon GUI JSON first; HTML/CSS later, per UI root | Native Babylon; HTML later for menus |
| Physics | Havok; movement written the Babylon way | No `move_and_slide` imitation |
| Shaders | Ported by hand | 12 shaders don't justify a translator |
| Live reload | Full page reload | Simple; hot-swap only if restarts get annoying |
| First targets | Box playground, then Omni Fighters slice | Prove each feature on something tiny first |
| Mapped nodes vs custom Babylon nodes | Map first | Mapped nodes are visible in Godot's viewport |
| godot-wry for embedded preview | Rejected | Native webview renders on top of the editor UI |
