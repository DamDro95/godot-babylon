// Loads the headless export of res://main.tscn into Babylon's NullEngine
// (no browser, no GPU) and checks the scene came out right.
// Run with `npm test` from web/, which exports the scene first.
import { test } from "node:test";
import assert from "node:assert/strict";
import { NullEngine, Scene, Mesh, FreeCamera, DirectionalLight, PBRMaterial } from "@babylonjs/core";
import { build } from "./.out/main.scene.js";

const engine = new NullEngine();
const scene = new Scene(engine);
const { root, nodes } = await build(scene, { assetBase: "/" });

const close = (actual, expected, msg) =>
  assert.ok(Math.abs(actual - expected) < 1e-4, `${msg}: expected ${expected}, got ${actual}`);
const closeVec = (v, [x, y, z], msg) => {
  close(v.x, x, `${msg}.x`);
  close(v.y, y, `${msg}.y`);
  close(v.z, z, `${msg}.z`);
};

test("every Godot node exists, keyed by its path", () => {
  assert.deepEqual(Object.keys(nodes).sort(), [".", "Camera", "Crate", "Ground", "Sun", "WorldEnvironment"]);
  assert.equal(root, nodes["."]);
  assert.equal(root.name, "Main");
});

test("hierarchy matches the scene tree", () => {
  for (const path of ["Camera", "Crate", "Ground", "Sun", "WorldEnvironment"]) {
    assert.equal(nodes[path].parent, root, `${path} should be a child of Main`);
  }
});

test("scene uses Godot's right-handed coordinates", () => {
  assert.equal(scene.useRightHandedSystem, true);
});

test("Crate is a box mesh at (0, 0.75, 0) with its material", () => {
  const crate = nodes["Crate"];
  assert.ok(crate instanceof Mesh);
  closeVec(crate.position, [0, 0.75, 0], "Crate.position");
  assert.equal(crate.getTotalVertices(), 24, "a box has 24 vertices");
  assert.ok(crate.material instanceof PBRMaterial);
  close(crate.material.roughness, 0.6, "Crate roughness");
});

test("Ground is a 10 x 10 mesh", () => {
  const ground = nodes["Ground"];
  assert.ok(ground instanceof Mesh);
  const { minimum, maximum } = ground.getBoundingInfo().boundingBox;
  close(maximum.x - minimum.x, 10, "Ground width");
  close(maximum.z - minimum.z, 10, "Ground depth");
});

test("Camera is the active camera at (0, 2.5, 6)", () => {
  const cam = nodes["Camera"];
  assert.ok(cam instanceof FreeCamera);
  assert.equal(scene.activeCamera, cam);
  closeVec(cam.position, [0, 2.5, 6], "Camera.position");
});

test("Sun is a directional light", () => {
  assert.ok(nodes["Sun"] instanceof DirectionalLight);
});

test("Crate carries its behavior metadata", () => {
  assert.equal(nodes["Crate"].metadata.behavior, "Spin");
  assert.deepEqual(nodes["Crate"].metadata.props, { speed: 1.5 });
});
