
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import subprocess
import os
from urllib.parse import urlsplit

# Project directory
PROJECT_FOLDER = os.path.dirname(os.path.abspath(__file__))

# Compiler and input file
COMPILER = os.path.join(PROJECT_FOLDER, "NexC")
INPUT_FILE = os.path.join(PROJECT_FOLDER, "ide_input.txt")

# Vercel frontend URL
FRONTEND_URL = "https://nexc-kappa.vercel.app"


class NexCServer(BaseHTTPRequestHandler):

    def do_GET(self):
        path = urlsplit(self.path).path

        if self.path in ("/", "/health"):
            self.send_response(200)
            self.send_header("Content-Type", "text/plain")
            self.end_headers()
            self.wfile.write(b"NexC backend is running.")
            return

        self.send_error(404)

    def do_HEAD(self):
        path = urlsplit(self.path).path

        if self.path in ("/", "/health"):
            self.send_response(200)
            self.end_headers()
            return

        self.send_error(404)

    def do_OPTIONS(self):
        path = urlsplit(self.path).path

        if self.path == "/run":
            self.send_response(204)
            self.send_header(
                "Access-Control-Allow-Origin",
                FRONTEND_URL
            )
            self.send_header(
                "Access-Control-Allow-Methods",
                "POST, OPTIONS"
            )
            self.send_header(
                "Access-Control-Allow-Headers",
                "Content-Type"
            )
            self.end_headers()
            return

        self.send_error(404)

    def do_POST(self):
        path = urlsplit(self.path).path

        if path != "/run":
            self.send_error(404)
            return

        try:

            length = int(self.headers.get("Content-Length", 0))

            if length <= 0 or length > 100000:
                raise ValueError("Invalid or oversized request.")

            request_data = self.rfile.read(length)
            data = json.loads(request_data)

            if not isinstance(data, dict):
                raise ValueError("Invalid request data.")

            code = data.get("code", "")

            if not isinstance(code, str) or len(code) > 100000:
                raise ValueError("Invalid or oversized source code.")

            if not os.path.isfile(COMPILER):
                raise FileNotFoundError(
                    "NexC compiler was not found."
                )

            # Save source code
            with open(INPUT_FILE, "w", encoding="utf-8") as file:
                file.write(code)

            # Execute NexC compiler
            result = subprocess.run(
                [COMPILER, INPUT_FILE],
                cwd=PROJECT_FOLDER,
                capture_output=True,
                text=True,
                timeout=10,
                errors="replace"
            )

            full_output = result.stdout

            if result.stderr:
                full_output += "\n" + result.stderr

            # Separate compiler sections
            mips = ""
            binary = ""

            if "MIPS64 Assembly" in full_output:

                before_mips, remaining = full_output.split(
                    "MIPS64 Assembly", 1
                )

                mips_section = remaining

                if "Binary / Hexadecimal" in mips_section:
                    mips, binary = mips_section.split(
                        "Binary / Hexadecimal", 1
                    )
                else:
                    mips = mips_section

                output = before_mips.strip()

                # Keep compilation status in Output tab
                if "Compilation finished:" in mips:
                    mips, status_text = mips.split(
                        "Compilation finished:", 1
                    )

                    output += (
                        "\n\nCompilation finished:" + status_text
                    )

            else:
                output = full_output

            response = {
                "success": (
                    result.returncode == 0
                    and "Compilation finished: no errors."
                    in full_output
                ),
                "output": output,
                "mips": (
                    mips.strip()
                    or "No MIPS64 output available."
                ),
                "binary": (
                    binary.strip()
                    or "No binary / hexadecimal output available."
                )
            }

            self.send_json(response)

        except Exception as error:

            self.send_json({
                "success": False,
                "error": str(error),
                "output": "Compiler error: " + str(error),
                "mips": "",
                "binary": ""
            }, 500)

    def send_json(self, data, status=200):

        response = json.dumps(data).encode("utf-8")

        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header(
            "Access-Control-Allow-Origin",
            FRONTEND_URL
        )
        self.send_header(
            "Content-Length",
            str(len(response))
        )
        self.end_headers()
        self.wfile.write(response)


# Start server
PORT = int(os.environ.get("PORT", 8000))

server = HTTPServer(("0.0.0.0", PORT), NexCServer)

print(f"NexC backend is running on port {PORT}!")
print("Press CTRL+C to stop the server.")

server.serve_forever()
