"""Exercise the installed stdio server using Codex's real initialization envelope."""
import base64
import hashlib
import json
import os
from pathlib import Path
import subprocess
import struct
import sys
import tempfile


def save_from_browser(binary, env, capture):
    origin = "chrome-extension://ihhbcpjoodemnhmdanhkppfpmbbdkfgb/"
    payload = json.dumps({"id": "popup", "action": "save", "mode": "prototype",
                          "capture": capture}).encode()
    process = subprocess.run(
        [binary, "--browser-host", origin], env=env,
        input=struct.pack("<I", len(payload)) + payload,
        stdout=subprocess.PIPE, check=True, timeout=10)
    length, = struct.unpack("<I", process.stdout[:4])
    assert length == len(process.stdout) - 4
    reply = json.loads(process.stdout[4:])
    assert reply["id"] == "popup" and "error" not in reply, reply


def verify(binary, root):
    env = dict(os.environ, DESIGNSPEC_LIBRARY=str(root))
    feed_manifest = root / "inspiration-feed" / "feed.json"
    had_feed = feed_manifest.exists()
    with subprocess.Popen([binary], env=env, text=True, stdin=subprocess.PIPE, stdout=subprocess.PIPE) as server:
        seq = 0

        def send(method, params, notification=False):
            nonlocal seq
            request = {"jsonrpc": "2.0", "method": method, "params": params}
            if not notification:
                seq += 1
                request["id"] = seq
            server.stdin.write(json.dumps(request) + "\n")
            server.stdin.flush()
            if notification:
                return
            for message in server.stdout:
                response = json.loads(message)
                if response.get("id") == seq:
                    assert "result" in response, response
                    return response["result"]
            raise RuntimeError("MCP closed before responding")

        def tool(name, arguments=None, error=False):
            result = send("tools/call", {"name": name, "arguments": arguments or {}})
            assert bool(result.get("isError")) == error, result
            return result["content"][0]["text"]

        def info(text):
            return json.JSONDecoder().raw_decode(text)[0]

        try:
            init = send("initialize", {"protocolVersion": "2025-06-18",
                        "capabilities": {"experimental": {"codex/auth-change": {}}, "elicitation": {"form": {}, "url": {}}},
                        "clientInfo": {"name": "designspec-test", "version": "1"}})
            assert init["serverInfo"]["name"] == "designspec"
            send("notifications/initialized", {}, True)
            catalog = {item["name"]: item for item in send("tools/list", {})["tools"]}
            assert len(catalog) == 19
            for name in ("list_inspirations", "get_inspiration"):
                hints = catalog[name]["annotations"]
                assert not hints["readOnlyHint"] and hints["openWorldHint"] and not hints["destructiveHint"]
            for kind in ["component", "motion", "icon", "palette", "font"]:
                assert info(tool("list_elements", {"kind":kind}))["count"] >= 1
            assert info(tool("get_inspiration", {"site":"govuk-tables"}))["sourceURL"].startswith("https://")
            sites = info(tool("list_inspirations"))
            assert "govuk-tables" in {site["id"] for site in sites["inspirations"]}
            assert feed_manifest.exists() == had_feed
            first = info(tool("list_inspirations", {"scope": "works", "limit": "1"}))
            if feed_manifest.exists():
                assert "note" not in first
            else:
                assert "离线示例" in first["note"]
            work, = first["inspirations"]
            assert first["total"] >= 2 and first["count"] == 1 and first["next_offset"] == "1"
            second = info(tool("list_inspirations", {"scope": "works", "limit": "1", "offset": first["next_offset"]}))
            assert second["inspirations"][0]["id"] != work["id"]
            detail = info(tool("get_inspiration", {"scope": "works", "site": work["id"]}))
            assert detail["title"] == work["title"] and detail["sourceURL"] == work["sourceURL"]
            assert detail.get("note") == first.get("note")
            assert detail["posterURL"].startswith(("file://", "https://"))
            filtered = info(tool("list_inspirations", {"scope": "works", "query": work["title"], "category": work["category"]}))
            assert work["id"] in {row["id"] for row in filtered["inspirations"]}
            assert info(tool("list_inspirations", {"scope": "works", "offset": str(first["total"])}))["count"] == 0
            tool("list_inspirations", {"scope": "works", "limit": "101"}, error=True)
            tool("get_inspiration", {"scope": "works", "site": "absent-work"}, error=True)
            assert info(tool("list_capture_tabs")) == []
            tool("capture_webpage", {"tab":"missing"}, error=True)
            assert catalog["list_styles"]["annotations"]["readOnlyHint"]
            assert info(tool("list_styles", {"scope": "builtin", "platform": "web"}))["styles"][0]["slug"] == "airtable"
            card = info(tool("get_style", {"style": "airtable"}))
            assert "colors:" in card["content"]
            assert any(path.endswith("/source/LICENSE") for path in card["source_files"].splitlines())
            assert info(tool("list_elements", {"kind": "component"}))["count"] > 0
            assert "<table" in info(tool("get_element", {"element": "status-list"}))["example"]
            tool("get_style", {"style": 4}, error=True)
            tool("create_prototype", {"requirement": "表格", "style": "airtable", "platform": "other"}, error=True)
            assert info(tool("list_prototypes"))["count"] == 0
            assert info(tool("list_docs"))["templates"][0]["id"] == "prd"
            standalone = info(tool("create_doc", {"scope": "独立订单说明"}))
            assert standalone["state"] == "pending" and "prototype" not in standalone
            resumed = info(tool("get_doc", {"doc": standalone["id"]}))
            assert resumed["template"] == "prd" and resumed["scope"] == "独立订单说明"
            Path(resumed["doc_path"]).write_text("# 独立订单说明")
            assert info(tool("get_doc", {"doc": standalone["id"]}))["state"] == "ready"
            p = info(tool("create_prototype", {"requirement": "待处理清单", "style": "airtable"}))
            args = {"prototype": p["id"]}
            assert info(tool("get_prototype", args))["state"] == "pending"
            html = "<!doctype html><html><head><title>清单</title></head><body>清单</body></html>"
            Path(p["draft_path"]).write_text(html)
            sha = info(tool("get_prototype", args))["draft_sha256"]
            assert sha == hashlib.sha256(html.encode()).hexdigest()
            tool("publish_prototype", dict(args, digest="stale", checks="结构测试"), error=True)
            tool("publish_prototype", dict(args, digest=sha, checks="结构测试"))
            assert Path(p["published_path"]).read_text() == html
            assert info(tool("get_prototype", args))["published_checks"] == "结构测试"
            assert info(tool("list_prototypes"))["prototypes"][0]["style"] == "airtable"
            rev = info(tool("revise_prototype", dict(args, instruction="修改标题")))
            assert Path(rev["draft_path"]).read_text() == html
            new = info(tool("add_page", dict(args, title="订单详情")))
            assert len(new["published_pages"]) == 1 and len(new["draft_pages"]) == 2
            other = Path(new["new_page_path"])
            assert not other.exists() and "draft_sha256" not in new
            assert info(tool("add_page", dict(args, title="订单详情")))["new_page_path"] == str(other)
            other.write_text('<!doctype html><html><body><a href="index.html">返回</a></body></html>')
            unlinked = info(tool("get_prototype",args))["draft_sha256"]
            tool("publish_prototype",dict(args,digest=unlinked,checks="缺少入口"),error=True)
            assert Path(p["published_path"]).read_text() == html
            Path(p["draft_path"]).write_text('<!doctype html><html><body><a href="'+other.name+'">详情</a></body></html>')
            sha = info(tool("get_prototype",args))["draft_sha256"]
            tool("publish_prototype",dict(args,digest=sha,checks="结构测试"))
            assert len(info(tool("get_prototype",args))["published_pages"]) == 2
            doc = info(tool("create_doc", dict(args, scope="页面需求")))
            assert Path(doc["template_path"]).is_file()
            Path(doc["doc_path"]).write_text("# 范围\n\n支持查看列表。")
            assert info(tool("get_doc", {"doc": doc["id"]}))["state"] == "ready"
            assert doc["id"] in {row["id"] for row in info(tool("list_docs"))["docs"]}
            Path(p["published_path"]).parent.rename(root / "removed-prototype")
            recovered = info(tool("get_doc", {"doc": doc["id"]}))
            assert recovered["doc_path"] == doc["doc_path"] and "prototype_issue" in recovered
            image = root / "mark.png"
            image.write_bytes(base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAIAAACQkWg2AAAAFklEQVR4nGNQqfMnCTGMahjVMHw1AAD1oPEBvP3S8AAAAABJRU5ErkJggg=="))
            image_card = info(tool("extract_style", {"file": str(image), "title": "绿色参考"}))
            assert image_card["palette"] == "#247E4F"
            image_draft = info(tool("import_prototype", {"file": str(image)}))
            assert image_draft["state"] == "pending" and Path(image_draft["reference_files"]).is_file()
            source = root / "reference.html"
            source.write_text('<!doctype html><html><body style="color:#23352b"><img src="mark.png"></body></html>')
            local_card = info(tool("extract_style", {"file": str(source)}))
            assert "#23352B" in local_card["palette"]
            imported = info(tool("import_prototype", {"file": str(source)}))
            assert imported["state"] == "needs_resources" and imported["source_missing_resources"] == ["mark.png"]
            capture = {"title": "完整网页", "url": "https://example.org/orders", "html": html,
                       "colors": [], "fonts": [], "missing": [],
                       "screenshot": "data:image/png;base64," + base64.b64encode(image.read_bytes()).decode()}
            for title, missing in [("完整网页", []), ("网页缺图", ["订单状态图标"])]:
                save_from_browser(binary, env, dict(capture, title=title, missing=missing))
                found, = info(tool("list_prototypes", {"query": title}))["prototypes"]
                saved = info(tool("get_prototype", {"prototype": found["id"]}))
                preview = Path(saved["published_path"])
                assert Path(saved["draft_path"]).read_text() == html
                assert (preview.parent / "references/reference.png").read_bytes() == image.read_bytes()
                assert "published_checks" not in saved
                if missing:
                    assert saved["state"] == "needs_resources" and not preview.exists()
                    assert saved["source_missing_resources"] == missing and not saved["published_pages"]
                else:
                    assert saved["state"] == "ready" and preview.read_text() == html
                    assert len(saved["published_pages"]) == 1
            # An open MCP connection must notice another process importing a feed or caching a preview.
            entry = {"id": "feed-update", "title": "Revised Work", "category": "Web",
                     "creatorName": "Jane", "sourceUrl": "https://example.org/work", "aspectW": 4,
                     "aspectH": 3, "posterUrl": "/media/cover.png"}
            feed_manifest.parent.mkdir(exist_ok=True)
            replacement = feed_manifest.with_suffix(".new")
            replacement.write_text(json.dumps({"version": 1, "mediaBaseUrl": "https://example.org", "items": [entry]}))
            replacement.replace(feed_manifest)
            args = {"scope": "works", "site": entry["id"]}
            assert info(tool("get_inspiration", args))["posterURL"] == "https://example.org/media/cover.png"
            cover = feed_manifest.parent / "media-cache" / "cover.png"
            cover.parent.mkdir(exist_ok=True)
            cover.write_bytes(image.read_bytes())
            assert info(tool("get_inspiration", args))["posterURL"] == cover.resolve().as_uri()
            print("Passed: MCP handshake, 13 compatible tools, multipage publishing, local imports and native browser saves.")
        finally:
            server.stdin.close()
            try:
                server.wait(timeout=4)
            except subprocess.TimeoutExpired:
                server.terminate()


if __name__ == "__main__":
    installed = Path.home() / "Applications/DesignSpec.app/Contents/MacOS/designspec-mcp"
    with tempfile.TemporaryDirectory() as temp:
        verify(sys.argv[1] if len(sys.argv) > 1 else installed, Path(temp))
