pragma Singleton
import QtQuick
import Quickshell

// Starting programs from the shell: through `uwsm app`, each in its own
// unit, so restarting the shell doesn't kill them. Short helpers run
// directly.
Singleton {
    // argv: a command and its arguments; env: extra environment
    function app(argv, env) {
        const command = ["uwsm", "app", "--"].concat(Array.from(argv));
        Quickshell.execDetached(env ? { command: command, environment: env } : command);
    }

    // a desktop entry by id, as the launcher opens it
    function desktop(id) {
        app([id + ".desktop"]);
    }
}
