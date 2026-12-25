"""Reads the string literals of a Swift file (used by check-strings.py).

It understands comments, escapes, interpolations (also nested) and multi-line strings, which
a regular expression does not.
"""
from dataclasses import dataclass


@dataclass
class Literal:
    start: int          # where the opening quote is
    end: int            # just after the closing quote
    line: int
    text: str           # what the program sees, with %@ in the place of every interpolation
    before: str         # the code just before it, on one line
    nested: bool        # whether it is inside the interpolation of another one


def _unescape(source, i):
    """The character of an escape that starts at `i` (a backslash), and where it ends."""
    c = source[i + 1]
    if c == "u":
        close = source.index("}", i)
        return chr(int(source[i + 3:close], 16)), close + 1
    return {"n": "\n", "t": "\t", "r": "\r", "0": "\0"}.get(c, c), i + 2


def literals(source):
    found = []

    def skip_comment(i):
        if source.startswith("//", i):
            end = source.find("\n", i)
            return len(source) if end < 0 else end
        depth, i = 1, i + 2
        while depth and i < len(source):
            if source.startswith("/*", i): depth, i = depth + 1, i + 2
            elif source.startswith("*/", i): depth, i = depth - 1, i + 2
            else: i += 1
        return i

    def code(i, nested):
        """Goes over code until the end, or until the parenthesis that closes an interpolation."""
        depth = 0
        while i < len(source):
            c = source[i]
            if source.startswith(("//", "/*"), i): i = skip_comment(i); continue
            if c == '"' or (c == "#" and source[i:i + 2] in ('#"',)): i = string(i, nested); continue
            if nested:
                if c == "(": depth += 1
                elif c == ")":
                    if depth == 0: return i + 1
                    depth -= 1
            i += 1
        return i

    def string(start, nested):
        raw = source[start] == "#"
        i = start + (1 if raw else 0)
        many = source.startswith('"""', i)
        quote = '"""' if many else '"'
        close = quote + ("#" if raw else "")
        i += len(quote)
        out = []
        slot = len(found)
        found.append(None)
        while not source.startswith(close, i):
            c = source[i]
            if c == "\\" and not raw:
                if source[i + 1] == "(":
                    i = code(i + 2, True)
                    out.append("%@")
                elif many and source[i + 1] == "\n":
                    # The line goes on in the next one.
                    out.append("\0")
                    i += 2
                else:
                    char, i = _unescape(source, i)
                    out.append(char)
            else:
                out.append(c)
                i += 1
        text = "".join(out)
        if many:
            lines = text.split("\n")
            # The indentation of the closing quotes is not part of the text.
            indent = len(lines[-1])
            body = "\n".join(lines[1:-1])
            text = "\n".join(l[indent:] for l in body.split("\n"))
            parts = text.split("\0")
            text = parts[0] + "".join(p[indent:] for p in parts[1:])
        before = " ".join(source[max(0, start - 120):start].split())
        found[slot] = Literal(start, i + len(close), source.count("\n", 0, start) + 1, text, before, nested)
        return i + len(close)

    code(0, False)
    return found
