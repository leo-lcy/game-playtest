"""Synchronous capture using the separately installed TypeSafe Mario package."""
from typesafe_mario.actions import Action, ACTION_TO_INDEX, JUMP_ACTIONS, JUMP_RELEASE_ACTION
from typesafe_mario.runner import create_mario_env, _unwrap_ram
from typesafe_mario.state import MarioStateParser


def play(policy, recorder, budget):
    env = create_mario_env("SuperMarioBros-1-1-v0", render_mode="rgb_array")
    player = MarioStateParser(decision_horizon_frames=8)
    evidence = MarioStateParser(decision_horizon_frames=8)
    history = dict(previous_action=None, previous_reward=0.0, previous_latency_ms=0.0,
                   previous_response_delay_frames=0)
    try:
        _, info = env.reset(seed=123)
        for _ in range(budget):
            state = player.parse(info, _unwrap_ram(env), **history)
            if state.dead or state.clear:
                break
            decision = policy.choose(state, tuple(Action))
            recorder.begin(state, decision)
            action = decision.action
            buttons = [action] * 8
            if state.grounded and action in JUMP_ACTIONS:
                buttons[0] = JUMP_RELEASE_ACTION[action]
            reward = 0.0
            for button in buttons:
                frame, delta, done, cutoff, info = env.step(ACTION_TO_INDEX[button])
                recorder.frame(frame)
                reward += float(delta)
                if done or cutoff:
                    break
            history.update(previous_action=action.value, previous_reward=reward,
                           previous_latency_ms=decision.latency_ms)
            after = evidence.parse(info, _unwrap_ram(env), **history)
            recorder.end(after, done or cutoff)
            if recorder.phase != "playing":
                break
    finally:
        env.close()
        if hasattr(policy, "close"):
            policy.close()
