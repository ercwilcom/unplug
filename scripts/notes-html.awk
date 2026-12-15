# The changelog, as the little HTML Sparkle's update sheet renders.
# Covers what CHANGELOG.md uses: paragraphs, "- " bullets wrapped at two spaces, **bold**,
# *italic*, `code`, "## [x.y.z]" headings. Escapes &<> first so the XML stays valid.

function esc(s) {
  gsub(/&/, "\\&amp;", s); gsub(/</, "\\&lt;", s); gsub(/>/, "\\&gt;", s)
  return s
}
function inline(s,   t) {
  while (match(s, /\*\*[^*]+\*\*/)) {
    t = substr(s, RSTART + 2, RLENGTH - 4)
    s = substr(s, 1, RSTART - 1) "<b>" t "</b>" substr(s, RSTART + RLENGTH)
  }
  while (match(s, /`[^`]+`/)) {
    t = substr(s, RSTART + 1, RLENGTH - 2)
    s = substr(s, 1, RSTART - 1) "<code>" t "</code>" substr(s, RSTART + RLENGTH)
  }
  # Italics last: bold and code are already consumed.
  while (match(s, /\*[^*]+\*/)) {
    t = substr(s, RSTART + 1, RLENGTH - 2)
    s = substr(s, 1, RSTART - 1) "<i>" t "</i>" substr(s, RSTART + RLENGTH)
  }
  return s
}
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
function flush() {
  if (buf == "") { mode = ""; return }
  if (mode == "li") {
    if (!inlist) { print "<ul>"; inlist = 1 }
    print "<li>" inline(esc(buf)) "</li>"
  } else {
    if (inlist) { print "</ul>"; inlist = 0 }
    print "<p>" inline(esc(buf)) "</p>"
  }
  buf = ""; mode = ""
}
/^[ \t]*$/ { flush(); next }
# A version heading closes the list before it.
/^## \[/ {
  flush()
  if (inlist) { print "</ul>"; inlist = 0 }
  v = $0; sub(/^## \[/, "", v); sub(/\].*$/, "", v)
  print "<h3>" esc(v) "</h3>"
  next
}
/^- /      { flush(); buf = substr($0, 3); mode = "li"; next }
/^[ \t]+/  { buf = (buf == "" ? trim($0) : buf " " trim($0)); next }
{
  if (mode == "li") flush()
  buf = (buf == "" ? $0 : buf " " $0); mode = "p"
}
END { flush(); if (inlist) print "</ul>" }
