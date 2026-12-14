import { Engine, Scene, ArcRotateCamera, Vector3 } from "@babylonjs/core";
import { build } from "./generated/main.scene.js"; // <- generated from res://main.tscn
import { attachBehaviors } from "./runtime.js";
import * as behaviors from "./generated/behaviors.js"; // all res://behaviors/*.js

const canvas = document.getElementById("app");
const engine = new Engine(canvas, true);
const scene = new Scene(engine);

const { nodes } = await build(scene, { assetBase: "/godot/" });

// Fallback so the scene is visible even before you add a camera in Godot.
if (!scene.activeCamera) {
  new ArcRotateCamera("devCamera", -Math.PI / 2, 1.1, 10, Vector3.Zero(), scene);
}
scene.activeCamera.attachControl(canvas, true);

attachBehaviors(scene, nodes, behaviors);

engine.runRenderLoop(() => scene.render());
window.addEventListener("resize", () => engine.resize());
