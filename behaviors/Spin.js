import * as BABYLON from "@babylonjs/core";

// Godot metadata on the node:  behavior = "Spin",  props = { "speed": 1.5 }
export default class Spin {
  constructor(node, props) {
    this.node = node;
    this.speed = props.speed ?? 1;
  }

  update(dt) {
    this.node.rotate(BABYLON.Axis.Y, this.speed * dt, BABYLON.Space.LOCAL);
  }
}
