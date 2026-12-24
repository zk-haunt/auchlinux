pragma Singleton
import QtQuick
import Quickshell

// impasto's translation hook: English only, like the shell.
Singleton {
    function t(text: string): string {
        return text;
    }
    function tIn(room: string, text: string): string {
        return text;
    }
}
