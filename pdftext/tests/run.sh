#!/usr/bin/env bash
# The program as a user runs it: builds pdftext and compares what it prints for a real PDF file
# (tests/files/printed.pdf, made by the macOS print system from four lines of text).
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
NV="${NV:-nv}"
failed=0

check() {  # name, expected, actual
    if [[ "$2" == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1"; echo "  expected: $2"; echo "  got:      $3"; failed=1; fi
}

# The program is built beside templates/, where an installed one has its pages.
"$NV" build -o pdftext.bin > /dev/null || { echo "FAIL nv build"; exit 1; }
P="$PWD/pdftext.bin"
TEXT=$'Hello from a real PDF.\nSecond line with some more words.\nA paragraph after a blank line: 1 2 3.'

check "the text of a file"      "$TEXT"                              "$($P tests/files/printed.pdf)"
check "one page"                "$TEXT"                              "$($P --page 1 tests/files/printed.pdf)"
check "with page marks"         $'--- page 1 ---\n'"$TEXT"           "$($P --marks tests/files/printed.pdf)"
check "about the file"          $'version: 1.3\npages:   1'          "$($P --info tests/files/printed.pdf)"
check "a page that is not there" "pdftext: there is no page 7: the file has 1" "$($P --page 7 tests/files/printed.pdf 2>&1)"
check "a file that is not there" "pdftext: pdf: cannot read nowhere.pdf"       "$($P nowhere.pdf 2>&1)"
check "a file that is no PDF"    "pdftext: pdf: not a PDF file: there is no %PDF- at its start" "$($P nv.pkg 2>&1)"
$P > /dev/null 2>&1;            check "no file: status 2" "2" "$?"
$P nowhere.pdf > /dev/null 2>&1; check "unreadable: status 1" "1" "$?"

$P --serve nowhere.pdf > /dev/null 2>&1; check "--serve with a file: status 2" "2" "$?"

check "pages that are nowhere"   "pdftext: web: there is no directory 'no-pages' of pages in $PWD or beside the program" "$($P --serve --server.templates no-pages 2>&1)"

# The same program as a web site: started on a port of its own, asked with curl, and stopped.
# It is started from another directory, so its pages are found beside the program and not from here.
if command -v curl > /dev/null; then
    PORT=$((20000 + RANDOM % 20000))
    SITE="http://127.0.0.1:$PORT"
    LOG="$PWD/tests/serve.log"
    (cd tests/files && exec "$P" --serve --server.port "$PORT" > "$LOG" 2>&1) &
    SERVER=$!
    for _ in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$SITE/" && break; sleep 0.2; done
    JSON='{"name":"printed.pdf","version":"1.3","pageCount":1,"title":"","author":"","pages":[{"number":1,"text":"Hello from a real PDF.\nSecond line with some more words.\nA paragraph after a blank line: 1 2 3."}]}'
    check "served: a file as JSON"   "$JSON" "$(curl -s -F document=@tests/files/printed.pdf "$SITE/api/text")"
    check "served: a file as a page" "<pre>Hello from a real PDF." "$(curl -s -F document=@tests/files/printed.pdf "$SITE/text" | grep '<pre>')"
    check "served: the form"         "200" "$(curl -s -o /dev/null -w '%{http_code}' "$SITE/")"
    check "served: no PDF"           '{"error":"pdf: not a PDF file: there is no %PDF- at its start"} 422' "$(curl -s -w ' %{http_code}' -F document=@nv.pkg "$SITE/api/text")"
    check "served: the stylesheet"   "200 text/css; charset=utf-8" "$(curl -s -o /dev/null -w '%{http_code} %{content_type}' "$SITE/static/style.css")"
    curl -s -o tests/logo.out "$SITE/static/logo.png"
    check "served: the picture"      "the same" "$(cmp -s tests/logo.out static/logo.png && echo the same)"
    rm -f tests/logo.out
    check "served: the error page"   "<h2>404</h2>" "$(curl -s -H 'Accept: text/html' "$SITE/nowhere" | grep '<h2>')"
    check "served: where it listens" "pdftext: listening on $SITE" "$(head -1 tests/serve.log)"
    kill "$SERVER" 2> /dev/null; wait "$SERVER" 2> /dev/null
    rm -f tests/serve.log

    # Over https, with the certificate that the tests of web have: curl trusts it by --cacert, and not without.
    CERT="$PWD/../web/tests/files/site.crt"
    SITE="https://localhost:$PORT"
    "$P" --serve --server.port "$PORT" --server.certificate "$CERT" --server.key "${CERT%.crt}.key" > "$LOG" 2>&1 &
    SERVER=$!
    for _ in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null --cacert "$CERT" "$SITE/" && break; sleep 0.2; done
    check "https: a file as JSON"    "$JSON" "$(curl -s --cacert "$CERT" -F document=@tests/files/printed.pdf "$SITE/api/text")"
    check "https: where it listens"  "pdftext: listening on https://127.0.0.1:$PORT" "$(head -1 "$LOG")"
    curl -s -o /dev/null "$SITE/"; check "https: a certificate nobody signed is refused" "60" "$?"
    kill "$SERVER" 2> /dev/null; wait "$SERVER" 2> /dev/null
    rm -f "$LOG"
    "$P" --serve --server.certificate nowhere.crt --server.key nowhere.key > /dev/null 2>&1; check "https: no such certificate: status 1" "1" "$?"
else
    echo "skip served: curl is not installed"
fi

rm -f pdftext.bin
exit $failed
