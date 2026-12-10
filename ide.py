
import tkinter as tk
from tkinter import scrolledtext, messagebox
import subprocess
import os

PROJECT_FOLDER = os.path.dirname(os.path.abspath(__file__))
COMPILER = os.path.join(PROJECT_FOLDER, "NexC.exe")
INPUT_FILE = os.path.join(PROJECT_FOLDER, "ide_input.txt")


def run_nexc():
    code = editor.get("1.0", tk.END)

    if not os.path.exists(COMPILER):
        messagebox.showerror("Error", "NexC.exe was not found.")
        return

    with open(INPUT_FILE, "w", encoding="utf-8") as file:
        file.write(code)

    try:
        result = subprocess.run(
            [COMPILER, INPUT_FILE],
            cwd=PROJECT_FOLDER,
            capture_output=True,
            text=True,
            timeout=10
        )

        output.delete("1.0", tk.END)
        output.insert(tk.END, result.stdout)

        if result.stderr:
            output.insert(tk.END, "\n" + result.stderr)

    except subprocess.TimeoutExpired:
        output.delete("1.0", tk.END)
        output.insert(tk.END, "Error: Program execution timed out.")

    except Exception as error:
        messagebox.showerror("Execution Error", str(error))


window = tk.Tk()
window.title("NexC IDE")
window.geometry("1000x700")

title = tk.Label(
    window,
    text="NexC Programming Language IDE",
    font=("Arial", 18, "bold")
)
title.pack(pady=10)

editor_label = tk.Label(window, text="Code Editor", font=("Arial", 11, "bold"))
editor_label.pack(anchor="w", padx=10)

editor = scrolledtext.ScrolledText(
    window,
    height=18,
    font=("Consolas", 12),
    undo=True
)
editor.pack(fill=tk.BOTH, expand=True, padx=10, pady=5)

run_button = tk.Button(
    window,
    text="Run NexC",
    font=("Arial", 11, "bold"),
    bg="#2d7d46",
    fg="white",
    command=run_nexc
)
run_button.pack(pady=8)

output_label = tk.Label(window, text="Program Output", font=("Arial", 11, "bold"))
output_label.pack(anchor="w", padx=10)

output = scrolledtext.ScrolledText(
    window,
    height=14,
    font=("Consolas", 11),
    state=tk.NORMAL
)
output.pack(fill=tk.BOTH, expand=True, padx=10, pady=5)

window.mainloop()
