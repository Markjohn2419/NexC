
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import subprocess
import os

# Project directory
PROJECT_FOLDER = os.path.dirname(os.path.abspath(__file__))

# Compiler and input file
COMPILER = os.path.join(PROJECT_FOLDER, "NexC.exe")
INPUT_FILE = os.path.join(PROJECT_FOLDER, "ide_input.txt")


class NexCServer(BaseHTTPRequestHandler):

    def do_GET(self):

        if self.path == "/":
            self.path = "/index.html"

        filename = os.path.join(
            PROJECT_FOLDER,
            self.path.lstrip("/")
        )

        if not os.path.isfile(filename):
            self.send_error(404)
            return

        extension = os.path.splitext(filename)[1]

        content_types = {
            ".html": "text/html",
            ".css": "text/css",
            ".js": "application/javascript"
        }

        content_type = content_types.get(
            extension,
            "application/octet-stream"
        )

        with open(filename, "rb") as file:
            content = file.read()

        self.send_response(200)
        self.send_header("Content-Type", content_type)
        self.end_headers()
        self.wfile.write(content)

    def do_POST(self):

        if self.path != "/run":
            self.send_error(404)
            return

        try:

            length = int(self.headers.get("Content-Length", 0))
            request_data = self.rfile.read(length)
            data = json.loads(request_data)

            code = data.get("code", "")

            if not isinstance(code, str) or len(code) > 100000:
                raise ValueError("Invalid or oversized source code.")

            if not os.path.isfile(COMPILER):
                raise FileNotFoundError("NexC.exe was not found.")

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

                # Keep compilation status in the Output tab
                if "Compilation finished:" in mips:
                    mips, status_text = mips.split(
                        "Compilation finished:", 1
                    )
                    output += "\n\nCompilation finished:" + status_text

            else:
                output = full_output

            response = {
                "success": result.returncode == 0 and
                           "Compilation finished: no errors." in full_output,
                "output": output,
                "mips": mips.strip() or "No MIPS64 output available.",
                "binary": binary.strip() or "No binary / hexadecimal output available."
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
        self.send_header("Content-Length", str(len(response)))
        self.end_headers()
        self.wfile.write(response)


# Start server
server = HTTPServer(("127.0.0.1", 8000), NexCServer)

print("NexC IDE is running!")
print("Open http://127.0.0.1:8000 in your browser.")
print("Press CTRL+C to stop the server.")

server.serve_forever()
