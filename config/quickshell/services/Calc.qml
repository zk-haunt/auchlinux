pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Super+C calculator: qalc if installed (units, currencies, dates), else a
// built-in evaluator (never eval()). Last 50 results in calc-history.json.
Singleton {
    id: root

    // input and answer; `error` when the built-in can't parse
    property string expression: ""
    property string result: ""
    property bool approximate: false
    property string error: ""
    // the input the answer belongs to
    property string answeredFor: ""
    readonly property bool ready: answeredFor === expression && expression.trim() !== ""
    signal answered

    property bool hasQalc: false
    property string engine: hasQalc ? "qalc" : "built-in"

    // [{ expr, result }], newest first
    property var history: []

    function evaluate(text) {
        expression = text;
        if (text.trim() === "") {
            debounce.stop();
            result = "";
            error = "";
            approximate = false;
            answeredFor = "";
            return;
        }
        debounce.restart();
    }

    // for pasting: ASCII minus, no "≈"
    function plain(text) {
        return text.replace(/−/g, "-").trim();
    }

    function copy(text) {
        if (text)
            Quickshell.execDetached(["wl-copy", "--", plain(text)]);
    }

    // save the current one (deduped, newest first)
    function remember() {
        if (!result || error)
            return;
        const entry = { expr: expression.trim(), result: result };
        const next = [entry].concat(history.filter(h => h.expr !== entry.expr || h.result !== entry.result));
        save(next.slice(0, 50));
    }

    function forget(index) {
        const next = history.slice();
        next.splice(index, 1);
        save(next);
    }

    function clearHistory() {
        save([]);
    }

    function save(list) {
        history = list;
        historyFile.setText(JSON.stringify(list));
    }

    // qalc may come or go
    function checkEngine() {
        detect.running = true;
    }

    // built-in answers now; qalc when it replies
    function settle() {
        if (!hasQalc && !ready) {
            debounce.stop();
            run();
        }
    }

    function run() {
        const text = expression;
        if (text.trim() === "")
            return;
        if (!hasQalc) {
            show(builtin.calculate(text), text);
            return;
        }
        if (qalc.running) {
            qalc.again = true;   // answer the newest text once this one returns
            return;
        }
        qalc.asked = text;
        qalc.running = true;
    }

    function show(answer, text) {
        result = answer.result ?? "";
        approximate = answer.approximate ?? false;
        error = answer.error ?? "";
        answeredFor = text;
        answered();
    }

    Timer {
        id: debounce
        interval: 90
        onTriggered: root.run()
    }

    Process {
        id: detect
        command: ["sh", "-c", "command -v qalc"]
        onExited: code => root.hasQalc = code === 0
    }

    Process {
        id: qalc

        property string asked: ""
        property bool again: false

        // -t: answer only; -m: 2 s limit; leading space stops "-..." as option
        command: ["qalc", "-t", "-m", "2000", " " + asked]
        stdout: StdioCollector {
            onStreamFinished: {
                if (qalc.asked !== root.expression)
                    return;   // typed on meanwhile; `again` runs the new text
                const lines = text.split("\n").map(l => l.trim()).filter(l => l);
                const answer = lines.length ? lines[lines.length - 1] : "";
                if (answer === "aborted")
                    root.show({ error: "Took too long" }, qalc.asked);
                else
                    root.show(answer ? { result: answer } : { error: "No answer" }, qalc.asked);
            }
        }
        onExited: {
            if (again) {
                again = false;
                Qt.callLater(root.run);
            }
        }
    }

    FileView {
        id: historyFile
        path: Quickshell.statePath("calc-history.json")
        printErrors: false
        onLoaded: {
            try {
                const list = JSON.parse(historyFile.text());
                if (Array.isArray(list))
                    root.history = list.filter(h => h && typeof h.expr === "string" && typeof h.result === "string");
            } catch (e) {}
        }
    }

    // built-in: recursive descent; calculate() -> { result, approximate } or { error }
    QtObject {
        id: builtin

        readonly property var functions: ({
            sqrt: Math.sqrt, cbrt: Math.cbrt, abs: Math.abs, exp: Math.exp,
            ln: Math.log, log: Math.log10, log10: Math.log10, log2: Math.log2,
            sin: Math.sin, cos: Math.cos, tan: Math.tan,
            asin: Math.asin, acos: Math.acos, atan: Math.atan,
            sinh: Math.sinh, cosh: Math.cosh, tanh: Math.tanh,
            floor: Math.floor, ceil: Math.ceil, round: Math.round, trunc: Math.trunc,
            min: Math.min, max: Math.max, hypot: Math.hypot, pow: Math.pow
        })
        readonly property var constants: ({ pi: Math.PI, "π": Math.PI, tau: 2 * Math.PI, e: Math.E })

        function tokenize(s) {
            const out = [];
            let i = 0;
            while (i < s.length) {
                const c = s[i];
                if (/\s/.test(c)) {
                    i++;
                    continue;
                }
                const num = /^(\d+\.?\d*|\.\d+)(e[+\-]?\d+)?/i.exec(s.slice(i));
                if (num) {
                    out.push({ t: "num", v: parseFloat(num[0]) });
                    i += num[0].length;
                    continue;
                }
                const word = /^[A-Za-zπ_][A-Za-z0-9_]*/.exec(s.slice(i));
                if (word) {
                    const w = word[0].toLowerCase();
                    if (w === "mod")
                        out.push({ t: "op", v: "mod" });
                    else if (w === "of")
                        out.push({ t: "op", v: "*" });
                    else if (w === "deg")
                        out.push({ t: "deg" });
                    else
                        out.push({ t: "id", v: w });
                    i += word[0].length;
                    continue;
                }
                const ops = { "+": "+", "-": "-", "−": "-", "*": "*", "×": "*", "·": "*", "/": "/", "÷": "/", "^": "^", "(": "(", ")": ")", ",": ",", "!": "!", "%": "%", "°": "deg" };
                if (ops[c] === undefined)
                    throw new Error(`Can't read “${c}”`);
                out.push(ops[c] === "deg" ? { t: "deg" } : { t: "op", v: ops[c] });
                i++;
            }
            return out;
        }

        function calculate(text) {
            let toks;
            try {
                toks = tokenize(text);
            } catch (e) {
                return { error: e.message };
            }
            let pos = 0;
            const peek = () => toks[pos];
            const isOp = (v) => peek() && peek().t === "op" && peek().v === v;
            const fail = (m) => {
                throw new Error(m);
            };

            // value + percent flag: "200 + 10%" is 220
            function expr() {
                let left = term();
                while (isOp("+") || isOp("-")) {
                    const op = toks[pos++].v;
                    const right = term();
                    const v = right.pct ? left.v * (1 + (op === "+" ? right.v : -right.v)) : (op === "+" ? left.v + right.v : left.v - right.v);
                    left = { v: v };
                }
                return left;
            }

            function startsValue() {
                const t = peek();
                return t && (t.t === "num" || t.t === "id" || (t.t === "op" && t.v === "("));
            }

            function term() {
                let left = unary();
                for (;;) {
                    if (isOp("*") || isOp("/") || isOp("mod")) {
                        const op = toks[pos++].v;
                        const right = unary();
                        if (op === "*")
                            left = { v: left.v * right.v };
                        else if (op === "/")
                            left = { v: left.v / right.v };
                        else
                            left = { v: left.v % right.v };
                    } else if (startsValue()) {
                        left = { v: left.v * unary().v };   // "2pi", "3(4+1)"
                    } else {
                        return left;
                    }
                }
            }

            function unary() {
                if (isOp("-")) {
                    pos++;
                    const r = unary();
                    return { v: -r.v, pct: r.pct };
                }
                if (isOp("+")) {
                    pos++;
                    return unary();
                }
                return power();
            }

            function power() {
                const base = postfix();
                if (isOp("^")) {
                    pos++;
                    return { v: Math.pow(base.v, unary().v) };   // right to left: 2^3^2 = 2^9
                }
                return base;
            }

            function factorial(n) {
                if (n < 0 || n !== Math.floor(n))
                    fail("! needs a whole number");
                if (n > 170)
                    return Infinity;
                let f = 1;
                for (let k = 2; k <= n; k++)
                    f *= k;
                return f;
            }

            function postfix() {
                let r = primary();
                for (;;) {
                    if (isOp("!")) {
                        pos++;
                        r = { v: factorial(r.v) };
                    } else if (isOp("%")) {
                        pos++;
                        r = { v: r.v / 100, pct: true };
                    } else if (peek() && peek().t === "deg") {
                        pos++;
                        r = { v: r.v * Math.PI / 180 };
                    } else {
                        return r;
                    }
                }
            }

            function primary() {
                const t = toks[pos++];
                if (!t)
                    fail("Unfinished");
                if (t.t === "num")
                    return { v: t.v };
                if (t.t === "op" && t.v === "(") {
                    const r = expr();
                    if (isOp(")"))
                        pos++;   // a missing ")" at the very end is forgiven
                    else if (peek())
                        fail("Missing )");
                    return { v: r.v };
                }
                if (t.t === "id") {
                    if (builtin.functions[t.v] !== undefined) {
                        if (!isOp("(")) {
                            return { v: builtin.functions[t.v](postfix().v) };
                        }
                        pos++;
                        const args = [];
                        if (!isOp(")")) {
                            args.push(expr().v);
                            while (isOp(",")) {
                                pos++;
                                args.push(expr().v);
                            }
                        }
                        if (isOp(")"))
                            pos++;
                        else if (peek())
                            fail("Missing )");
                        return { v: builtin.functions[t.v].apply(null, args) };
                    }
                    if (builtin.constants[t.v] !== undefined)
                        return { v: builtin.constants[t.v] };
                    fail(`Unknown “${t.v}”` + (root.hasQalc ? "" : " (units and currencies need qalc)"));
                }
                fail(t.t === "op" ? `Unexpected “${t.v}”` : "Unexpected input");
            }

            try {
                const r = expr();
                if (pos < toks.length)
                    fail(`Unexpected “${toks[pos].v ?? "°"}”`);
                return format(r.v);
            } catch (e) {
                return { error: e.message };
            }
        }

        // 12 significant digits; exponent outside 1e-9..1e15
        function format(x) {
            if (Number.isNaN(x))
                return { error: "Not a number" };
            if (!Number.isFinite(x))
                return { result: x > 0 ? "∞" : "−∞" };
            if (x === 0)
                x = 0;   // no "-0"
            const abs = Math.abs(x);
            let s;
            if (abs !== 0 && (abs >= 1e15 || abs < 1e-9))
                s = x.toExponential(11).replace(/\.?0+e/, "e").replace("e+", "e");
            else
                s = String(Number(x.toPrecision(12)));
            return {
                result: s.replace(/^-/, "−"),
                // "≈" only when 12 digits truncate
                approximate: Number(x.toPrecision(12)) !== Number(x.toPrecision(15))
            };
        }
    }

    Component.onCompleted: checkEngine()
}
