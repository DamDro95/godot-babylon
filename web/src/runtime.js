// Attaches JS behavior classes to nodes based on the Godot "behavior" metadata.
//
// A behavior is a plain class:
//   constructor(node, props, ctx)  node = Babylon node, props = Godot "props" metadata,
//                                  ctx = { scene, nodes }
//   start()        optional, called once after every behavior is constructed
//   update(dt)     optional, called every frame with dt in seconds
//   dispose()      optional
export function attachBehaviors(scene, nodes, registry) {
  const instances = [];
  for (const node of Object.values(nodes)) {
    const name = node.metadata?.behavior;
    if (!name) continue;
    const Behavior = registry[name];
    if (!Behavior) {
      console.warn(`No behavior named "${name}" (node ${node.metadata.godot.path})`);
      continue;
    }
    instances.push(new Behavior(node, node.metadata.props ?? {}, { scene, nodes }));
  }
  for (const b of instances) b.start?.();

  const observer = scene.onBeforeRenderObservable.add(() => {
    const dt = scene.getEngine().getDeltaTime() / 1000;
    for (const b of instances) b.update?.(dt);
  });

  return {
    instances,
    dispose() {
      scene.onBeforeRenderObservable.remove(observer);
      for (const b of instances) b.dispose?.();
    },
  };
}
