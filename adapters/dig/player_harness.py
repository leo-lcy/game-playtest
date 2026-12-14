import base64

ACTIONS = dict(wait="Release all keys", left="Hold Left Arrow to move left", right="Hold Right Arrow to move right",
               fire="Hold Space to fire downward", left_fire="Hold Left Arrow and Space",
               right_fire="Hold Right Arrow and Space")
INSTRUCTIONS = """You control the player in Dig Descent. Descend and stay alive.
Use the latest game frame to judge the player's position, nearby hazards and openings.
Left Arrow and Right Arrow move sideways. Space fires downward. Select a control to hold until the next decision.
The world pauses during inference. The chosen action advances up to 0.2 seconds of game time. recent lists previously applied controls.
A run stops when it reaches the shop. Choose movement and fire for the descent."""


def build_request(state):
    if set(state) != {"frame", "recent"}:
        raise ValueError("Invalid observation")
    frame = state["frame"]
    recent = state["recent"]
    if not isinstance(frame, str) or len(frame) > 350000 or not base64.b64decode(frame, validate=True).startswith(b"\xff\xd8"):
        raise ValueError("Invalid frame")
    if not isinstance(recent, list) or len(recent) > 5 or any(k not in ACTIONS for k in recent):
        raise ValueError("Invalid history")
    return {"model":"jev-latest", "state":{"screen":"dig-current-frame", "recent":recent},
            "assets":{"dig-current-frame":{"type":"image","format":"jpg","data_base64":frame}},
            "questions":{"action":{"type":"choice","instructions":INSTRUCTIONS,"criteria":ACTIONS}}}
