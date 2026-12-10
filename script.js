
// =====================================
// NexC IDE - JavaScript
// =====================================


// 1. Get HTML elements

const codeEditor = document.getElementById("codeEditor");
const fileInput = document.getElementById("fileInput");
const runButton = document.getElementById("runButton");
const exampleSelect = document.getElementById("exampleSelect");
const status = document.getElementById("status");


// 2. Editor elements

const lineNumbers = document.getElementById("lineNumbers");
const highlighting = document.getElementById("highlighting");
const highlightedCode = document.getElementById("highlightedCode");


// 3. Output elements

const outputContent = document.getElementById("outputContent");
const mipsContent = document.getElementById("mipsContent");
const binaryContent = document.getElementById("binaryContent");


// 4. Output tabs

const tabs = document.querySelectorAll(".tab");
const panels = document.querySelectorAll(".tab-content");


// =====================================
// NEXC EXAMPLE PROGRAMS
// =====================================

const examples = {

    hello: `START {
    SHOW "Hello, NexC!".
}`,

    variables: `START {
    HOLD INT age = 22.
    HOLD INT score = 95.
    HOLD CHAR name = "Mark John".

    SHOW name.
    SHOW age.
    SHOW score.
}`,

    arithmetic: `START {
    HOLD INT a = 20.
    HOLD INT b = 5.

    SHOW a + b.
    SHOW a - b.
    SHOW a * b.
    SHOW a / b.
}`,

    expressions: `START {
    HOLD INT a = 10.
    HOLD INT b = 5.
    HOLD INT result = 0.

    DO result = a + b * 2.

    SHOW result.
    SHOW (a + b) * 2.
}`,

    assignment: `START {
    HOLD INT score = 50.

    SHOW score.

    DO score = score + 25.

    SHOW score.

    DO score = score * 2.

    SHOW score.
}`
};


// =====================================
// EDITOR FUNCTIONS
// =====================================


// Escape HTML characters

function escapeHTML(text) {

    return text.replace(/[&<>"']/g, character => {

        const entities = {
            "&": "&amp;",
            "<": "&lt;",
            ">": "&gt;",
            '"': "&quot;",
            "'": "&#39;"
        };

        return entities[character];
    });
}


// Update line numbers and syntax highlighting

function updateEditor() {

    const code = codeEditor.value;

    // Update line numbers

    const totalLines = code.split("\n").length;

    lineNumbers.innerHTML = Array.from(
        { length: totalLines },
        (_, index) => index + 1
    ).join("<br>");


    // Escape source code

    let highlighted = escapeHTML(code);


    // Highlight NexC syntax

    const tokenPattern =
        /(&quot;.*?&quot;|\b(?:START|HOLD|DO|SHOW)\b|\b(?:INT|CHAR)\b|\b\d+\b)/g;

    highlighted = highlighted.replace(tokenPattern, token => {

        if (token.startsWith("&quot;")) {
            return `<span class="token-string">${token}</span>`;
        }

        if (/^(START|HOLD|DO|SHOW)$/.test(token)) {
            return `<span class="token-keyword">${token}</span>`;
        }

        if (/^(INT|CHAR)$/.test(token)) {
            return `<span class="token-type">${token}</span>`;
        }

        return `<span class="token-number">${token}</span>`;
    });


    highlightedCode.innerHTML = highlighted + "\n";
}


// Synchronize editor scrolling

codeEditor.addEventListener("scroll", () => {

    highlighting.scrollTop = codeEditor.scrollTop;
    highlighting.scrollLeft = codeEditor.scrollLeft;

    lineNumbers.scrollTop = codeEditor.scrollTop;
});


// Update highlighting while typing

codeEditor.addEventListener("input", updateEditor);


// Insert spaces when pressing Tab

codeEditor.addEventListener("keydown", event => {

    if (event.key === "Tab") {

        event.preventDefault();

        const start = codeEditor.selectionStart;
        const end = codeEditor.selectionEnd;

        codeEditor.setRangeText("    ", start, end, "end");

        updateEditor();
    }
});


// =====================================
// EXAMPLE SELECTOR
// =====================================

exampleSelect.addEventListener("change", () => {

    const selectedExample = exampleSelect.value;

    if (examples[selectedExample]) {

        codeEditor.value = examples[selectedExample];

        updateEditor();

        status.textContent =
            "Example loaded: " +
            exampleSelect.options[exampleSelect.selectedIndex].text;
    }
});


// =====================================
// OPEN SOURCE FILE
// =====================================

fileInput.addEventListener("change", event => {

    const file = event.target.files[0];

    if (!file) {
        return;
    }

    const reader = new FileReader();

    reader.onload = () => {

        codeEditor.value = reader.result;

        updateEditor();

        exampleSelect.value = "";

        status.textContent = "File loaded: " + file.name;
    };

    reader.readAsText(file);

    fileInput.value = "";
});


// =====================================
// OUTPUT TAB SWITCHING
// =====================================

tabs.forEach(tab => {

    tab.addEventListener("click", () => {

        tabs.forEach(item => {
            item.classList.remove("active");
        });

        panels.forEach(panel => {
            panel.classList.remove("active");
        });

        tab.classList.add("active");

        const selectedPanel = document.getElementById(
            tab.dataset.tab
        );

        selectedPanel.classList.add("active");
    });
});


// =====================================
// RUN NEXC COMPILER
// =====================================

runButton.addEventListener("click", async () => {

    const sourceCode = codeEditor.value;

    status.textContent = "Compiling...";

    runButton.disabled = true;
    runButton.textContent = "Running...";

    outputContent.textContent = "Running NexC compiler...";
    mipsContent.textContent = "Waiting for compiler...";
    binaryContent.textContent = "Waiting for compiler...";


    try {

        const response = await fetch("/run", {

            method: "POST",

            headers: {
                "Content-Type": "application/json"
            },

            body: JSON.stringify({
                code: sourceCode
            })
        });


       const responseText = await response.text();

        console.log("HTTP Status:", response.status);
        console.log("Response:", responseText);

        const result = JSON.parse(responseText);


        if (!response.ok) {
            throw new Error(
                result.error || "Compiler request failed."
            );
        }


        // Display compiler results

        outputContent.textContent = result.output;
        mipsContent.textContent = result.mips;
        binaryContent.textContent = result.binary;


        // Update compilation status

        status.textContent = result.success
            ? "Compilation successful"
            : "Compilation failed";


        // Return to Output tab

        document.querySelector(
            '[data-tab="output"]'
        ).click();


    } catch (error) {

        outputContent.textContent =
            "Error: " + error.message;

        status.textContent = "Error";


    } finally {

        runButton.disabled = false;
        runButton.textContent = "▶ Run NexC";
    }
});


// =====================================
// INITIALIZE EDITOR
// =====================================

updateEditor();
