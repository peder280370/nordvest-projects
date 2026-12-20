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

"$NV" build -o tests/pdftext.bin > /dev/null || { echo "FAIL nv build"; exit 1; }
P=tests/pdftext.bin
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

rm -f tests/pdftext.bin
exit $failed
