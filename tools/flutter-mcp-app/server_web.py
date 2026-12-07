import os
import sys
import json
import subprocess
import urllib.request
from http.server import HTTPServer, BaseHTTPRequestHandler

PORT = int(os.environ.get("ANTIGRAVITY_SIDECAR_WEB_PORT", "8099"))
FLUTTER_BIN = os.environ.get("FLUTTER_BIN", r"C:\src\flutter\bin\flutter.bat")
PROJECT_DIR = os.environ.get("FLUTTER_PROJECT_PATH", r"D:\Cafe_Order_main\Cafe-Order-main")
DASHBOARD_HTML = os.path.join(os.path.dirname(__file__), "dashboard.html")

def run_flutter_cmd(args):
    cmd = [FLUTTER_BIN] + args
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

def fetch_supabase_users_raw():
    url = "https://kainrvcifxryfqyjjanl.supabase.co/rest/v1/users?select=id,nama,email,role,dibuat_pada&order=dibuat_pada.asc"
    api_key = "sb_publishable_9BsKYUzLi5LhneJroN1oRA_RtfGu0H_"
    req = urllib.request.Request(url, headers={
        "apikey": api_key,
        "Authorization": f"Bearer {api_key}"
    })
    with urllib.request.urlopen(req, timeout=10) as response:
        return json.loads(response.read().decode("utf-8"))

def fetch_supabase_users():
    try:
        data = fetch_supabase_users_raw()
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

class SidecarHandler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        sys.stderr.write(f"[SidecarWeb] {format % args}\n")

    def do_OPTIONS(self):
        self.send_response(200)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")
        self.end_headers()

    def do_GET(self):
        if self.path == "/" or self.path.startswith("/?"):
            if os.path.exists(DASHBOARD_HTML):
                with open(DASHBOARD_HTML, "r", encoding="utf-8") as f:
                    content = f.read().encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "text/html; charset=utf-8")
                self.send_header("Access-Control-Allow-Origin", "*")
                self.send_header("Content-Length", str(len(content)))
                self.end_headers()
                self.wfile.write(content)
            else:
                self.send_response(404)
                self.end_headers()
        elif self.path == "/api/users":
            try:
                users = fetch_supabase_users_raw()
                resp = json.dumps({"users": users}).encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Access-Control-Allow-Origin", "*")
                self.send_header("Content-Length", str(len(resp)))
                self.end_headers()
                self.wfile.write(resp)
            except Exception as e:
                resp = json.dumps({"error": str(e)}).encode("utf-8")
                self.send_response(500)
                self.send_header("Content-Type", "application/json")
                self.end_headers()
                self.wfile.write(resp)
        else:
            self.send_response(404)
            self.end_headers()

    def do_POST(self):
        if self.path == "/api/action":
            length = int(self.headers.get("Content-Length", 0))
            body = self.rfile.read(length).decode("utf-8")
            try:
                data = json.loads(body)
                action = data.get("action", "")
                output = handle_flutter_action(action)
                resp = json.dumps({"output": output}).encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Access-Control-Allow-Origin", "*")
                self.send_header("Content-Length", str(len(resp)))
                self.end_headers()
                self.wfile.write(resp)
            except Exception as e:
                resp = json.dumps({"error": str(e)}).encode("utf-8")
                self.send_response(500)
                self.send_header("Content-Type", "application/json")
                self.end_headers()
                self.wfile.write(resp)
        else:
            self.send_response(404)
            self.end_headers()

def main():
    server = HTTPServer(("127.0.0.1", PORT), SidecarHandler)
    sys.stderr.write(f"[SidecarWeb] Server listening on http://127.0.0.1:{PORT}\n")
    server.serve_forever()

if __name__ == "__main__":
    main()
