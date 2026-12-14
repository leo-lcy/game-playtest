// Map observed changes to common evidence markers. The judge consumes only the marker format.
const adapters = {
  dig(before, after) {
    const events = [];
    if (Number.isFinite(before.hp) && Number.isFinite(after.hp) && before.hp > after.hp) events.push("damage");
    if (Number.isFinite(before.gems) && after.gems > before.gems) events.push("reward");
    if (!before.firing && after.firing) events.push("fire_input_started");
    if (before.phase !== after.phase) events.push(after.phase === "shop" ? "shop" : "end");
    return events;
  },
  skirmish(before, after) {
    const events = [];
    if (before.phase !== after.phase && after.phase === "end") events.push("end");
    if (before.turn !== after.turn) events.push("turn_change");
    if (Array.isArray(before.units) && Array.isArray(after.units)) {
      const next = new Map(after.units.map(unit => [unit.id, unit]));
      if (before.units.some(unit => !next.has(unit.id) || next.get(unit.id).hp < unit.hp)) events.push("damage");
    }
    return events;
  }
};

function eventKinds(game, before, after) {
  return adapters[game](before, after);
}
module.exports = {eventKinds};
