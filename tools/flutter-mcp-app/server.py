import sys
import os
import json
import subprocess
import urllib.request

FLUTTER_BIN = os.environ.get("FLUTTER_BIN", r"C:\src\flutter\bin\flutter.bat")
PROJECT_DIR = os.environ.get("FLUTTER_PROJECT_PATH", r"D:\Cafe_Order_main\Cafe-Order-main")
DASHBOARD_HTML_PATH = os.path.join(os.path.dirname(__file__), "dashboard.html")

def log(msg):
    sys.stderr.write(f"[flutter-mcp-app] {msg}\n")
    sys.stderr.flush()

def read_message():
    line = sys.stdin.readline()
    if not line:
        return None
    line = line.strip()
    if not line:
        return read_message()
    
    # Check if header format (Content-Length: 123)
    if line.lower().startswith("content-length:"):
        length = int(line.split(":")[1].strip())
        # skip next empty line
        sys.stdin.readline()
        content = sys.stdin.read(length)
        return json.loads(content)
    
    return json.loads(line)

def write_message(msg):
    payload = json.dumps(msg, ensure_ascii=False)
    # Output newline-delimited JSON
    sys.stdout.write(payload + "\n")
    sys.stdout.flush()

def run_flutter_cmd(args):
    cmd = [FLUTTER_BIN] + args
    log(f"Running command: {' '.join(cmd)} in {PROJECT_DIR}")
    try:
        proc = subprocess.run(
            cmd,
            cwd=PROJECT_DIR,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=120,
            shell=True
        )
        out = proc.stdout if proc.stdout else ""
        err = proc.stderr if proc.stderr else ""
        return (out + "\n" + err).strip()
    except Exception as e:
        return f"Error executing flutter command: {e}"

def fetch_supabase_users():
    url = "https://kainrvcifxryfqyjjanl.supabase.co/rest/v1/users?select=id,nama,email,role,dibuat_pada&order=dibuat_pada.asc"
    api_key = "sb_publishable_9BsKYUzLi5LhneJroN1oRA_RtfGu0H_"
    req = urllib.request.Request(url, headers={
        "apikey": api_key,
        "Authorization": f"Bearer {api_key}"
    })
    try:
        with urllib.request.urlopen(req, timeout=10) as response:
            data = json.loads(response.read().decode("utf-8"))
            lines = [f"{'NAMA':<20} | {'EMAIL':<28} | {'ROLE':<10} | {'PASSWORD'}"]
            lines.append("-" * 82)
            for u in data:
                lines.append(
                    f"{u.get('nama', ''):<20} | {u.get('email', ''):<28} | "
                    f"{u.get('role', ''):<10} | •••••••• (Terenkripsi Supabase Auth)"
                )
            return "\n".join(lines)
    except Exception as e:
        return f"Gagal mengambil data user Supabase: {e}"

def handle_flutter_action(action):
    if action == "devices":
        return run_flutter_cmd(["devices"])
    elif action == "pub_get":
        return run_flutter_cmd(["pub", "get"])
    elif action == "analyze":
        return run_flutter_cmd(["analyze"])
    elif action == "test":
        return run_flutter_cmd(["test"])
    elif action == "run_web":
        return run_flutter_cmd(["build", "web", "--release"])
    elif action == "users_data":
        return fetch_supabase_users()
    else:
        return f"Aksi '{action}' tidak dikenal."

def main():
    log("Server started.")
    while True:
        try:
            req = read_message()
            if req is None:
                break
            
            msg_id = req.get("id")
            method = req.get("method")
            params = req.get("params", {})

            # Notification without id
            if msg_id is None:
                if method == "notifications/initialized":
                    log("Client initialized.")
                continue

            # Standard MCP Handlers
            if method == "initialize":
                write_message({
                    "jsonrpc": "2.0",
                    "id": msg_id,
                    "result": {
                        "protocolVersion": "2024-11-05",
                        "capabilities": {
                            "tools": {},
                            "resources": {}
                        },
                        "serverInfo": {
                            "name": "flutter-mcp-app",
                            "version": "1.0.0"
                        }
                    }
                })

            elif method == "tools/list":
                write_message({
                    "jsonrpc": "2.0",
                    "id": msg_id,
                    "result": {
                        "tools": [
                            {
                                "name": "open_flutter_dashboard",
                                "title": "Flutter Cafe Hub",
                                "description": "Buka panel kontrol interaktif Flutter & Cafe Order di Antigravity",
                                "inputSchema": {
                                    "type": "object",
                                    "properties": {}
                                },
                                "_meta": {
                                    "ui": {
                                        "resourceUri": "ui://flutter/dashboard.html"
                                    },
                                    "com.google.antigravity/ui": {
                                        "entrypoints": [
                                            {"type": "aux_pane", "title": "Flutter Cafe Hub"},
                                            {"type": "global", "title": "Flutter Cafe Hub"}
                                        ]
                                    }
                                }
                            },
                            {
                                "name": "app_flutter_action",
                                "description": "Eksekusi aksi Flutter dari dalam MCP App",
                                "inputSchema": {
                                    "type": "object",
                                    "properties": {
                                        "action": {
                                            "type": "string",
                                            "description": "Nama aksi: devices, pub_get, analyze, test, run_web, users_data"
                                        }
                                    },
                                    "required": ["action"]
                                },
                                "_meta": {
                                    "ui": {
                                        "visibility": ["app"]
                                    }
                                }
                            }
                        ]
                    }
                })

            elif method == "resources/list":
                write_message({
                    "jsonrpc": "2.0",
                    "id": msg_id,
                    "result": {
                        "resources": [
                            {
                                "uri": "ui://flutter/dashboard.html",
                                "name": "Flutter Cafe Hub Dashboard",
                                "mimeType": "text/html;profile=mcp-app",
                                "_meta": {
                                    "ui": {
                                        "prefersBorder": False
                                    }
                                }
                            }
                        ]
                    }
                })

            elif method == "resources/read":
                uri = params.get("uri")
                if uri == "ui://flutter/dashboard.html":
                    html_content = ""
                    if os.path.exists(DASHBOARD_HTML_PATH):
                        with open(DASHBOARD_HTML_PATH, "r", encoding="utf-8") as f:
                            html_content = f.read()
                    write_message({
                        "jsonrpc": "2.0",
                        "id": msg_id,
                        "result": {
                            "contents": [
                                {
                                    "uri": uri,
                                    "mimeType": "text/html;profile=mcp-app",
                                    "text": html_content
                                }
                            ]
                        }
                    })
                else:
                    write_message({
                        "jsonrpc": "2.0",
                        "id": msg_id,
                        "error": {
                            "code": -32602,
                            "message": f"Resource {uri} tidak ditemukan."
                        }
                    })

            elif method == "tools/call":
                tool_name = params.get("name")
                tool_args = params.get("arguments", {})

                if tool_name == "open_flutter_dashboard":
                    write_message({
                        "jsonrpc": "2.0",
                        "id": msg_id,
                        "result": {
                            "content": [
                                {
                                    "type": "text",
                                    "text": "Flutter Cafe Hub UI berhasil dimuat di panel."
                                }
                            ],
                            "structuredContent": {
                                "status": "active",
                                "project": "Cafe Order",
                                "platform": "Flutter 3.50.1 / Dart 3.14.0"
                            }
                        }
                    })

                elif tool_name == "app_flutter_action":
                    act = tool_args.get("action", "")
                    output = handle_flutter_action(act)
                    write_message({
                        "jsonrpc": "2.0",
                        "id": msg_id,
                        "result": {
                            "content": [
                                {"type": "text", "text": output}
                            ],
                            "structuredContent": {
                                "action": act,
                                "output": output
                            }
                        }
                    })

                else:
                    write_message({
                        "jsonrpc": "2.0",
                        "id": msg_id,
                        "error": {
                            "code": -32601,
                            "message": f"Tool '{tool_name}' tidak ditemukan."
                        }
                    })

            else:
                write_message({
                    "jsonrpc": "2.0",
                    "id": msg_id,
                    "error": {
                        "code": -32601,
                        "message": f"Method '{method}' tidak didukung."
                    }
                })

        except Exception as ex:
            log(f"Exception in loop: {ex}")
            break

if __name__ == "__main__":
    main()
