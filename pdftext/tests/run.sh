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
# What it reads it keeps in the PostgreSQL of docker-compose.yml, which is started if it is not running,
# in a schema of this script's own, made anew.
psql() { docker compose exec -T postgres psql -q -tA -U pdftext -d pdftext -c "set client_min_messages = warning; $1"; }
if ! command -v curl > /dev/null; then
    echo "skip served: curl is not installed"
elif ! docker compose up -d --wait postgres > /dev/null 2>&1; then
    echo "skip served: docker compose could not start the PostgreSQL"
else
    PORT=$((20000 + RANDOM % 20000))
    SITE="http://127.0.0.1:$PORT"
    LOG="$PWD/tests/serve.log"
    STORE="postgres://pdftext:pdftext@localhost:5433/pdftext?schema=run_test"
    psql "drop schema if exists run_test cascade; create schema run_test"
    (cd tests/files && exec "$P" --serve --server.port "$PORT" --store.url "$STORE" > "$LOG" 2>&1) &
    SERVER=$!
    for _ in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$SITE/" && break; sleep 0.2; done
    # What the site answers with is a Document as JSON; when it was read differs from run to run.
    timeless() { sed 's/"savedAt":[0-9]*/"savedAt":0/'; }
    HEAD='{"owner":"","name":"printed.pdf","sha256":"'"$(shasum -a 256 tests/files/printed.pdf | cut -d' ' -f1)"'","version":"1.3","pageCount":1,"title":"","author":"","savedAt":0,"sender":"","id":1'
    JSON="$HEAD"',"pages":[{"number":1,"text":"Hello from a real PDF.\nSecond line with some more words.\nA paragraph after a blank line: 1 2 3.","problem":null,"documentId":1}]}'
    check "served: a file as JSON"   "$JSON" "$(curl -s -F document=@tests/files/printed.pdf "$SITE/api/text" | timeless)"
    check "served: a file as a page" "<pre>Hello from a real PDF." "$(curl -s -F document=@tests/files/printed.pdf "$SITE/text" | grep '<pre>')"
    check "served: the form"         "200" "$(curl -s -o /dev/null -w '%{http_code}' "$SITE/")"
    check "served: no PDF"           '{"error":"pdf: not a PDF file: there is no %PDF- at its start"} 422' "$(curl -s -w ' %{http_code}' -F document=@nv.pkg "$SITE/api/text")"
    check "served: the stylesheet"   "200 text/css; charset=utf-8" "$(curl -s -o /dev/null -w '%{http_code} %{content_type}' "$SITE/static/style.css")"
    curl -s -o tests/logo.out "$SITE/static/logo.png"
    check "served: the picture"      "the same" "$(cmp -s tests/logo.out static/logo.png && echo the same)"
    rm -f tests/logo.out
    check "served: the error page"   "<h2>404</h2>" "$(curl -s -H 'Accept: text/html' "$SITE/nowhere" | grep '<h2>')"
    check "served: what was read is kept" "[$HEAD,\"pages\":[]}]" "$(curl -s "$SITE/api/documents" | timeless)"
    check "served: and read again"   "$JSON" "$(curl -s "$SITE/api/documents/1" | timeless)"
    check "served: and is in the database" "printed.pdf|1" "$(psql "select d.name, count(*) from run_test.documents d join run_test.pages p on p.document_id = d.id group by d.name")"
    check "served: where it listens" "pdftext: listening on $SITE" "$(head -1 tests/serve.log)"
    kill "$SERVER" 2> /dev/null; wait "$SERVER" 2> /dev/null
    rm -f tests/serve.log

    # Over https, with the certificate that the tests of web have: curl trusts it by --cacert, and not without.
    CERT="$PWD/../web/tests/files/site.crt"
    SITE="https://localhost:$PORT"
    "$P" --serve --server.port "$PORT" --store.url "$STORE" --server.certificate "$CERT" --server.key "${CERT%.crt}.key" > "$LOG" 2>&1 &
    SERVER=$!
    for _ in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null --cacert "$CERT" "$SITE/" && break; sleep 0.2; done
    check "https: a file as JSON"    "$JSON" "$(curl -s --cacert "$CERT" -F document=@tests/files/printed.pdf "$SITE/api/text" | timeless)"
    check "https: forgotten"         '{"forgotten":1} 404' "$(curl -s --cacert "$CERT" -X DELETE "$SITE/api/documents/1") $(curl -s -o /dev/null -w '%{http_code}' --cacert "$CERT" "$SITE/api/documents/1")"
    check "https: where it listens"  "pdftext: listening on https://127.0.0.1:$PORT" "$(head -1 "$LOG")"
    curl -s -o /dev/null "$SITE/"; check "https: a certificate nobody signed is refused" "60" "$?"
    kill "$SERVER" 2> /dev/null; wait "$SERVER" 2> /dev/null
    rm -f "$LOG"
    check "https: and gone from the database" "0|0" "$(psql "select (select count(*) from run_test.documents), (select count(*) from run_test.pages)")"
    check "a store that cannot be"   "pdftext: the store cannot be opened: PostgreSQL: the server at localhost:5434 cannot be reached: connect to localhost:5434: refused" "$($P --serve --store.url postgres://pdftext:pdftext@localhost:5434/pdftext 2>&1)"
    check "a store that takes no such password" "pdftext: the store cannot be opened: PostgreSQL: the server at localhost:5433 refuses: password authentication failed for user \"pdftext\"" "$($P --serve --store.url postgres://pdftext:guess@localhost:5433/pdftext 2>&1)"
    "$P" --serve --store.url "$STORE" --server.certificate nowhere.crt --server.key nowhere.key > /dev/null 2>&1; check "https: no such certificate: status 1" "1" "$?"
    psql "drop schema run_test cascade"
fi

rm -f pdftext.bin
exit $failed
