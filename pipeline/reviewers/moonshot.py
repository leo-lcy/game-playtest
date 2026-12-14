"""Moonshot video upload and chat completion."""
import json
from urllib.error import HTTPError
from urllib.request import Request, urlopen
from uuid import uuid4


class Kimi:
    def __init__(self, base_url, key, model):
        self.base_url = base_url
        self.key = key
        self.model = model

    def request(self, path, body=None, content_type="application/json"):
        request = Request(self.base_url + path, data=body, headers={
            "Authorization": f"Bearer {self.key}", "Content-Type": content_type,
        })
        try:
            with urlopen(request, timeout=240) as response:
                return json.load(response)
        except HTTPError as error:
            if error.code == 401:
                raise ValueError(
                    f"Moonshot authorization failed (HTTP 401, {self.base_url}{path}). "
                    "Use --moonshot-region cn for mainland keys and global otherwise. "
                    "MOONSHOT_API_KEY takes precedence."
                ) from None
            try:
                code = json.load(error).get("error", {}).get("code")
            except (ValueError, AttributeError):
                code = None
            detail = f", code {code}" if isinstance(code, str) and code.isidentifier() else ""
            raise RuntimeError(f"Kimi {path} failed (HTTP {error.code}{detail}, model {self.model})") from None

    def upload(self, video):
        boundary = uuid4().hex
        prefix = (
            f'--{boundary}\r\nContent-Disposition: form-data; name="purpose"\r\n\r\nvideo\r\n'
            f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="playtest.mp4"\r\n'
            "Content-Type: video/mp4\r\n\r\n"
        )
        result = self.request("/files", prefix.encode() + video.read_bytes()
                              + f"\r\n--{boundary}--\r\n".encode(),
                              f"multipart/form-data; boundary={boundary}")
        return "ms://" + result["id"]

    def review(self, rubric, content):
        body = json.dumps({"model": self.model, "messages": [
            {"role": "system", "content": rubric}, {"role": "user", "content": content}
        ], "max_tokens": 4096, "thinking": {"type": "disabled"}}, ensure_ascii=False).encode()
        reply = self.request("/chat/completions", body, "application/json")["choices"][0]
        report = reply["message"].get("content")
        if reply.get("finish_reason") != "stop" or not report or not report.strip():
            raise ValueError("Incomplete Kimi review")
        return report.strip()
