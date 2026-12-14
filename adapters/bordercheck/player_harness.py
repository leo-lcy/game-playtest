"""Border Check player instructions and visible observation contract."""

ACTIONS = {"approve": "Stamp APPROVE", "deny": "Stamp DENY"}
INSTRUCTIONS = """You are a border officer. Check the traveler's nationality and each document against today's rules.
Nationality-specific rules apply only to that nationality. Check printed names and visible dates.
Approve eligible travelers and deny others. The recent field contains prior stamp feedback. Judge each case independently."""


def visible_state(state):
    if not isinstance(state, dict) or set(state) != {"desk", "recent"}:
        raise ValueError("Unexpected observation")
    desk = state["desk"]
    if not isinstance(desk, dict) or set(desk) != {"traveler", "documents", "rules", "notice"}:
        raise ValueError("Unexpected desk")
    for field in ("traveler", "rules", "notice"):
        if not isinstance(desk[field], str):
            raise ValueError("Invalid desk label")
    if not isinstance(desk["documents"], list) or len(desk["documents"]) > 4 or not all(isinstance(d, str) for d in desk["documents"]):
        raise ValueError("Invalid visible documents")
    recent = state["recent"]
    if not isinstance(recent, list) or len(recent) > 4:
        raise ValueError("Invalid history")
    for past in recent:
        if set(past) != {"desk", "choice", "feedback"} or past["choice"] not in ACTIONS or not isinstance(past["feedback"], str):
            raise ValueError("Invalid stamp record")
        visible_state({"desk": past["desk"], "recent": []})
    return state


def build_jev_request(state):
    return {"model": "jev-latest", "state": visible_state(state), "questions": {
        "stamp": {"type": "choice", "instructions": INSTRUCTIONS, "criteria": ACTIONS}
    }}
