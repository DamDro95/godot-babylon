# Godot → Babylon.js scene export

Use the Godot editor (2D/3D viewports, scene tree, inspector) to lay out scenes.
Every time you edit or save a scene, a plugin writes an equivalent Babylon.js
module to `web/src/generated/<scene>.scene.js`. Your JS code imports that module
and attaches behaviors to the nodes.

```
your-godot-project/
├── addons/babylon_export/      ← Godot plugin (GDScript, stock APIs only)
├── behaviors/                  ← your JS game code, editable inside Godot
├── main.tscn                   ← your scenes
└── web/                        ← Vite + Babylon app (.gdignore keeps Godot out)
    ├── src/generated/          ← written by the plugin, don't edit
    ├── src/runtime.js          ← attaches behaviors to nodes
    └── src/main.js             ← entry point
```

## Setup

1. Copy `addons/`, `behaviors/` and `web/` into your Godot project root.
2. In Godot: **Project → Project Settings → Plugins**, enable **Babylon Export**.
3. Open and save a scene (for example `main.tscn`). `web/src/generated/main.scene.js` appears.
4. In a terminal:
   ```
   cd web
   npm install
   npm run dev
   ```
5. Open the URL Vite prints. Keep it next to Godot: each edit re-exports within
   about 0.4 seconds, and Vite reloads the page.

Change the import in `src/main.js` if your scene is not `main.tscn`.

Settings (Project Settings → `babylon_export/`):
- `output_dir`: where generated files go (default `res://web/src/generated`)
- `export_on_change`: export on every edit; turn it off to export only on save

You can also run **Project → Tools → Export Scene to Babylon.js**.

## Writing JS behaviors (inside Godot)

1. Select a node in the scene tree.
2. **Project → Tools → Create JS Behavior for Selected Node**.
   This creates `res://behaviors/<NodeName>.js` from a template and sets the
   node's `behavior` metadata to it (undoable with Ctrl+Z).
3. Double-click the file in the FileSystem dock. It opens in Godot's script
   editor. (The plugin adds `js` to Editor Settings → Docks → FileSystem →
   Text File Extensions. If double-clicking doesn't open it, restart the editor once.)

Every `res://behaviors/*.js` file is registered automatically under its file
name, so `behaviors/Spin.js` is the behavior `Spin`. To reuse a behavior on
another node, add metadata `behavior = "Spin"` to it yourself.

A behavior is a plain class:

```js
import * as BABYLON from "@babylonjs/core";

export default class Spin {
  constructor(node, props, { scene, nodes }) { this.node = node; this.speed = props.speed ?? 1; }
  start() {}          // optional, after all behaviors exist
  update(dt) { this.node.rotate(BABYLON.Axis.Y, this.speed * dt, BABYLON.Space.LOCAL); }
  dispose() {}        // optional
}
```

Per-node settings go in a `props` metadata Dictionary, for example
`{ "speed": 2.5, "target": NodePath("../Player") }`. Types are converted like this:
- Vector3 → `BABYLON.Vector3`
- Vector2 → `{ x, y }`
- Color → `BABYLON.Color4`
- NodePath → a key into `nodes`, so `nodes[props.target]` gives you that Babylon node

Godot's script editor treats `.js` as plain text: there's no JS autocomplete or
error checking. For bigger files, open the same `behaviors/` folder in VS Code;
both editors work on the same files.

## What gets converted

| Godot | Babylon |
|---|---|
| Node3D | TransformNode (position, rotation, scale) |
| MeshInstance3D with Box/Sphere/Capsule/Cylinder/Torus/Plane/Quad mesh | MeshBuilder primitive |
| StandardMaterial3D | PBRMaterial (albedo color + texture, metallic, roughness, emission, transparency, unlit, cull) |
| Instanced `.glb` / `.gltf` scene | Loaded with the glTF loader and parented in place |
| Camera3D | FreeCamera (fov, near/far, orthographic); the `current` camera becomes active |
| DirectionalLight3D / OmniLight3D / SpotLight3D | DirectionalLight / PointLight / SpotLight |
| WorldEnvironment | Clear color and ambient color |
| Node2D, Sprite2D, Camera2D | Nodes on the z = 0 plane, 1 unit = 1 px, Y flipped; sprites as textured quads ordered by z_index and tree order |
| Anything else | Empty TransformNode, so the hierarchy and paths still match |

The scene uses `scene.useRightHandedSystem = true`, so Godot 3D coordinates
carry over unchanged. In JS, `nodes` is keyed by the Godot node path relative to
the scene root (`"."` is the root, `"Enemies/Goblin"`, …).

Not converted yet (each one is listed as a warning comment at the top of the
generated file and in the Godot output panel on save):
- shadows
- ArrayMesh / imported mesh resources (instance the `.glb` instead)
- ShaderMaterial
- sprite regions/frames
- physics
- animations
- Godot scripts

Light intensities use different units in the two engines, so expect to retune them.

## Assets

The generated code calls `url("res://…")`, which resolves against the
`assetBase` you pass to `build()`. During development, `vite.config.js` serves
the Godot project folder at `/godot/`, so `res://models/tree.glb` loads from
`/godot/models/tree.glb`. For a production build, copy the asset folders you
use into `web/public/` and pass `assetBase: "/"`.
