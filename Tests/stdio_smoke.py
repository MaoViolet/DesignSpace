"""Exercise the installed stdio server using Codex's real initialization envelope."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def verify(binary, root):
    env = dict(os.environ, DESIGNSPEC_LIBRARY=str(root))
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
            assert len(catalog) == 12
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
            doc = info(tool("create_doc", dict(args, scope="页面需求")))
            assert Path(doc["template_path"]).is_file()
            Path(doc["doc_path"]).write_text("# 范围\n\n支持查看列表。")
            assert info(tool("get_doc", {"doc": doc["id"]}))["state"] == "ready"
            assert doc["id"] in {row["id"] for row in info(tool("list_docs"))["docs"]}
            Path(p["published_path"]).parent.rename(root / "removed-prototype")
            recovered = info(tool("get_doc", {"doc": doc["id"]}))
            assert recovered["doc_path"] == doc["doc_path"] and "prototype_issue" in recovered
            print("Codex handshake, 11 compatible tools, draft publication, and invalid input checks passed.")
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
