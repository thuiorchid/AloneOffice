#!/usr/bin/env python3
# SPDX-FileCopyrightText: Euro-Office contributors
# SPDX-License-Identifier: AGPL-3.0-only
"""Minimal compliant WOPI host for testing the Euro-Office word-only DOCX editor."""

import argparse
import http.server
import io
import json
import os
import threading
import urllib.parse
import zipfile
from datetime import datetime, timezone


def make_minimal_docx(text: str = "Hello WOPI DOCX") -> bytes:
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as zf:
        zf.writestr(
            "[Content_Types].xml",
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
            '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
            '<Default Extension="xml" ContentType="application/xml"/>'
            '<Override PartName="/word/document.xml" '
            'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
            "</Types>",
        )
        zf.writestr(
            "_rels/.rels",
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" '
            'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" '
            'Target="word/document.xml"/>'
            "</Relationships>",
        )
        zf.writestr(
            "word/document.xml",
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
            f"<w:body><w:p><w:r><w:t>{text}</w:t></w:r></w:p></w:body>"
            "</w:document>",
        )
    return buf.getvalue()


class WopiStore:
    def __init__(self, initial_text: str = "Hello WOPI DOCX"):
        self.lock = threading.RLock()
        self.files = {
            "sample": {
                "name": "sample.docx",
                "content": make_minimal_docx(initial_text),
                "wopi_lock": None,
                "version": 1,
                "last_modified": datetime.now(timezone.utc).isoformat(),
            }
        }
        self.events = []

    def record(self, op: str, file_id: str, status: int, detail: str = ""):
        with self.lock:
            self.events.append(
                {
                    "op": op,
                    "file_id": file_id,
                    "status": status,
                    "detail": detail,
                }
            )


def make_handler(store: WopiStore, expected_token: str):
    class Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self, fmt, *args):
            pass

        def _auth_ok(self) -> bool:
            parsed = urllib.parse.urlparse(self.path)
            qs = urllib.parse.parse_qs(parsed.query)
            token = (qs.get("access_token") or [""])[0]
            auth = self.headers.get("Authorization", "")
            if auth.startswith("Bearer "):
                token = token or auth[7:]
            return token == expected_token

        def _send_json(self, status: int, payload: dict, extra_headers=None):
            body = json.dumps(payload).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            if extra_headers:
                for k, v in extra_headers.items():
                    self.send_header(k, v)
            self.end_headers()
            self.wfile.write(body)

        def _parse_path(self):
            parsed = urllib.parse.urlparse(self.path)
            parts = [p for p in parsed.path.split("/") if p]
            return parts

        def do_GET(self):
            parts = self._parse_path()
            parsed = urllib.parse.urlparse(self.path)
            qs = urllib.parse.parse_qs(parsed.query)
            if parts == ["events"]:
                with store.lock:
                    events = list(store.events)
                return self._send_json(200, {"events": events})

            if parts == ["launch"]:
                editor_url = (qs.get("editor") or ["http://localhost:32769"])[0].rstrip("/")
                wopi_host = (qs.get("wopi_host") or ["http://172.17.0.1:18080"])[0].rstrip("/")
                fid = (qs.get("file_id") or ["sample"])[0]
                wopisrc = urllib.parse.quote(f"{wopi_host}/wopi/files/{fid}", safe="")
                action = f"{editor_url}/hosting/wopi/word/edit?wopisrc={wopisrc}"
                html = (
                    "<!doctype html><html><body>"
                    f'<form id="f" method="POST" action="{action}">'
                    f'<input type="hidden" name="access_token" value="{expected_token}"/>'
                    '<input type="hidden" name="access_token_ttl" value="0"/>'
                    "</form><script>document.getElementById('f').submit();</script>"
                    "</body></html>"
                ).encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "text/html; charset=utf-8")
                self.send_header("Content-Length", str(len(html)))
                self.end_headers()
                self.wfile.write(html)
                return

            if len(parts) == 2 and parts[0] == "inspect":
                fid = parts[1]
                with store.lock:
                    f = store.files.get(fid)
                    if not f:
                        return self._send_json(404, {"error": "not found"})
                    doc_xml = ""
                    try:
                        with zipfile.ZipFile(io.BytesIO(f["content"]), "r") as zf:
                            if "word/document.xml" in zf.namelist():
                                doc_xml = zf.read("word/document.xml").decode("utf-8", errors="replace")
                    except Exception as exc:
                        doc_xml = f"error: {exc}"
                    return self._send_json(200, {
                        "name": f["name"],
                        "version": f["version"],
                        "size": len(f["content"]),
                        "wopi_lock": f["wopi_lock"],
                        "document_xml": doc_xml,
                    })

            if not self._auth_ok():
                return self._send_json(401, {"error": "unauthorized"})

            if len(parts) == 3 and parts[:2] == ["wopi", "files"]:
                fid = parts[2]
                with store.lock:
                    f = store.files.get(fid)
                    if not f:
                        store.record("CheckFileInfo", fid, 404)
                        return self._send_json(404, {"error": "not found"})
                    info = {
                        "BaseFileName": f["name"],
                        "OwnerId": "owner-1",
                        "Size": len(f["content"]),
                        "UserId": "user-1",
                        "UserFriendlyName": "Test User",
                        "Version": str(f["version"]),
                        "LastModifiedTime": f["last_modified"],
                        "UserCanWrite": True,
                        "SupportsLocks": True,
                        "SupportsUpdate": True,
                        "UserCanNotWriteRelative": False,
                    }
                store.record("CheckFileInfo", fid, 200)
                return self._send_json(200, info)

            if len(parts) == 4 and parts[:2] == ["wopi", "files"] and parts[3] == "contents":
                fid = parts[2]
                with store.lock:
                    f = store.files.get(fid)
                    if not f:
                        store.record("GetFile", fid, 404)
                        return self._send_json(404, {"error": "not found"})
                    data = f["content"]
                store.record("GetFile", fid, 200, f"bytes={len(data)}")
                self.send_response(200)
                self.send_header("Content-Type", "application/octet-stream")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)
                return

            return self._send_json(404, {"error": "unknown route"})

        def do_POST(self):
            parts = self._parse_path()
            if not self._auth_ok():
                return self._send_json(401, {"error": "unauthorized"})

            length = int(self.headers.get("Content-Length") or "0")
            body = self.rfile.read(length) if length > 0 else b""
            override = (self.headers.get("X-WOPI-Override") or "").upper()
            req_lock = self.headers.get("X-WOPI-Lock", "")

            if len(parts) == 4 and parts[:2] == ["wopi", "files"] and parts[3] == "contents":
                fid = parts[2]
                with store.lock:
                    f = store.files.get(fid)
                    if not f:
                        return self._send_json(404, {"error": "not found"})
                    if f["wopi_lock"] and f["wopi_lock"] != req_lock:
                        store.record("PutFile", fid, 409, f"lock_mismatch")
                        return self._send_json(409, {"error": "lock mismatch"}, {"X-WOPI-Lock": f["wopi_lock"]})
                    f["content"] = body
                    f["version"] += 1
                    f["last_modified"] = datetime.now(timezone.utc).isoformat()
                    ver = f["version"]
                    lm = f["last_modified"]
                store.record("PutFile", fid, 200, f"bytes={len(body)} v={ver}")
                return self._send_json(200, {"LastModifiedTime": lm}, {"X-WOPI-ItemVersion": str(ver)})

            if len(parts) == 3 and parts[:2] == ["wopi", "files"]:
                fid = parts[2]
                with store.lock:
                    f = store.files.get(fid)
                    if not f:
                        return self._send_json(404, {"error": "not found"})

                    if override == "LOCK":
                        if f["wopi_lock"] and f["wopi_lock"] != req_lock:
                            store.record("Lock", fid, 409)
                            return self._send_json(409, {"error": "locked"}, {"X-WOPI-Lock": f["wopi_lock"]})
                        f["wopi_lock"] = req_lock
                        store.record("Lock", fid, 200)
                        return self._send_json(200, {})

                    if override == "REFRESH_LOCK":
                        if f["wopi_lock"] != req_lock:
                            store.record("RefreshLock", fid, 409)
                            return self._send_json(409, {"error": "lock mismatch"}, {"X-WOPI-Lock": f["wopi_lock"] or ""})
                        store.record("RefreshLock", fid, 200)
                        return self._send_json(200, {})

                    if override == "UNLOCK":
                        if f["wopi_lock"] and f["wopi_lock"] != req_lock:
                            store.record("Unlock", fid, 409)
                            return self._send_json(409, {"error": "lock mismatch"}, {"X-WOPI-Lock": f["wopi_lock"]})
                        f["wopi_lock"] = None
                        store.record("Unlock", fid, 200)
                        return self._send_json(200, {})

                    if override == "GET_LOCK":
                        store.record("GetLock", fid, 200)
                        return self._send_json(200, {}, {"X-WOPI-Lock": f["wopi_lock"] or ""})

                    if override == "PUT_RELATIVE":
                        new_id = f"rel-{len(store.files) + 1}"
                        target_name = self.headers.get("X-WOPI-SuggestedTarget") or f"{new_id}.docx"
                        if target_name.startswith("."):
                            target_name = f"copy{target_name}"
                        store.files[new_id] = {
                            "name": target_name,
                            "content": body,
                            "wopi_lock": None,
                            "version": 1,
                            "last_modified": datetime.now(timezone.utc).isoformat(),
                        }
                        store.record("PutRelativeFile", fid, 200, target_name)
                        host = self.headers.get("Host", "127.0.0.1")
                        return self._send_json(200, {
                            "Name": target_name,
                            "Url": f"http://{host}/wopi/files/{new_id}?access_token={expected_token}",
                        })

            return self._send_json(501, {"error": f"unsupported override {override}"})

    return Handler


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--host", default="0.0.0.0")
    parser.add_argument("--port", type=int, default=18080)
    parser.add_argument("--token", default="test-wopi-token")
    args = parser.parse_args()

    store = WopiStore()
    server = http.server.ThreadingHTTPServer((args.host, args.port), make_handler(store, args.token))
    print(f"Mock WOPI host listening on http://{args.host}:{args.port}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
