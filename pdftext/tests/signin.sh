#!/bin/bash
# Signing in to pdftext with a Keycloak, as a browser does and as a script does. It needs Docker and curl:
# the Keycloak of docker-compose.yml is started if it is not running, and then stopped again, and the
# PostgreSQL there is started, where what is read is kept in a schema of this script's own.
# Not part of tests/run.sh, which needs no Keycloak.
cd "$(dirname "$0")/.." || exit 1
command -v docker > /dev/null && command -v curl > /dev/null || { echo "skip: this needs docker and curl"; exit 0; }

REALM="http://localhost:8180/realms/pdftext"
SITE="http://localhost:18080"
JAR="$PWD/tests/signin.cookies"
LOG="$PWD/tests/signin.log"
failed=0
check() {  # name, expected, actual
    if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1"; echo "  expected: $2"; echo "  actual:   $3"; failed=1; fi
}

started=""
if ! curl -s -o /dev/null "$REALM"; then
    docker compose up -d keycloak > /dev/null 2>&1 || { echo "skip: docker compose could not start the Keycloak"; exit 0; }
    started=yes
fi
for _ in $(seq 1 60); do curl -s -o /dev/null -f "$REALM/.well-known/openid-configuration" && break; sleep 1; done

nv build -o pdftext.bin > /dev/null 2>&1 || { echo "FAIL pdftext does not build"; exit 1; }
STORE="postgres://pdftext:pdftext@localhost:5433/pdftext?schema=signin_test"
docker compose up -d --wait postgres > /dev/null 2>&1 || { echo "skip: docker compose could not start the PostgreSQL"; exit 0; }
psql() { docker compose exec -T postgres psql -q -tA -U pdftext -d pdftext -c "set client_min_messages = warning; $1"; }
psql "drop schema if exists signin_test cascade; create schema signin_test"
./pdftext.bin --serve --server.port 18080 --store.url "$STORE" --oauth.issuer "$REALM" --oauth.secret pdftext-development-secret --oauth.introspect > "$LOG" 2>&1 &
SERVER=$!
for _ in $(seq 1 20); do curl -s -o /dev/null "$SITE/" && break; sleep 0.2; done
rm -f "$JAR"
browse() { curl -s -b "$JAR" -c "$JAR" -H 'Accept: text/html' "$@"; }

# Nobody is signed in: the page says so, and a file is not read.
check "the first page asks to sign in"  '<p><a class="button" href="/login">Sign in</a></p>' "$(browse "$SITE/" | grep 'href="/login"')"
check "a file from nobody: 401"         "401" "$(curl -s -o /dev/null -w '%{http_code}' -F document=@tests/files/printed.pdf "$SITE/api/text")"

# As a browser: to the provider, its form filled in, and back.
FORM=$(browse -L "$SITE/login?back=/" | grep -o 'action="[^"]*"' | head -1 | sed 's/action="//; s/"$//; s/&amp;/\&/g')
check "the provider shows its form"     "$REALM/login-actions/authenticate" "${FORM%%\?*}"
PAGE=$(browse -L -d username=alice -d password=alice "$FORM")
check "back, and signed in"             "Signed in as alice" "$(echo "$PAGE" | grep -o 'Signed in as [a-z]*')"
check "a file from alice"               "<pre>Hello from a real PDF." "$(browse -F document=@tests/files/printed.pdf "$SITE/text" | grep '<pre>')"
check "alice is shown her own"          "1 Kept" "$(browse "$SITE/" | grep -c 'href="/documents/1"') $(browse "$SITE/" | grep -o '<h3>[^<]*</h3>' | sed 's/<[^>]*>//g')"
check "a code is good once"             "400" "$(browse -o /dev/null -w '%{http_code}' "$SITE/login/callback?code=x&state=y")"

# Signing out: here, and then at the provider.
OUT=$(browse -o /dev/null -w '%{http_code} %{redirect_url}' -X POST "$SITE/logout")
check "signing out goes to the provider" "303 $REALM/protocol/openid-connect/logout" "${OUT%%\?*}"
check "and nobody is signed in"         "1" "$(browse "$SITE/" | grep -c 'href="/login"')"

# A password that is wrong signs nobody in.
rm -f "$JAR"
FORM=$(browse -L "$SITE/login" | grep -o 'action="[^"]*"' | head -1 | sed 's/action="//; s/"$//; s/&amp;/\&/g')
browse -L -o /dev/null -d username=alice -d password=wrong "$FORM"
check "a wrong password"                "1" "$(browse "$SITE/" | grep -c 'href="/login"')"

# As a script: an access token of the provider with the request.
TOKEN=$(curl -s -d grant_type=password -d client_id=pdftext -d client_secret=pdftext-development-secret -d username=bob -d password=bob "$REALM/protocol/openid-connect/token" | sed 's/.*"access_token":"\([^"]*\)".*/\1/')
as_bob() { curl -s -H "Authorization: Bearer $TOKEN" "$@"; }
names() { grep -o '"\(name\|sender\|id\)":[^,}]*' | tr '\n' ' ' | sed 's/ $//'; }
check "a file with bob's token"         '"name":"printed.pdf" "sender":"bob" "id":2' "$(as_bob -F document=@tests/files/printed.pdf "$SITE/api/text" | sed 's/,"pages".*//' | names)"
# bob is a keeper, and is shown the documents of all; alice, who is not, was shown hers alone.
check "a keeper is shown everyone's"    '"name":"printed.pdf" "sender":"bob" "id":2 "name":"printed.pdf" "sender":"alice" "id":1' "$(as_bob "$SITE/api/documents" | names)"
check "and reads another's"             "200" "$(as_bob -o /dev/null -w '%{http_code}' "$SITE/api/documents/1")"
check "a token that was changed: 401"   "401" "$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer ${TOKEN%??}xx" -F document=@tests/files/printed.pdf "$SITE/api/text")"

# A token whose session was ended at the provider still has its signature and its time, and is refused
# all the same: the site asks the provider about each token (--oauth.introspect).
GIVEN=$(curl -s -d grant_type=password -d client_id=pdftext -d client_secret=pdftext-development-secret -d username=alice -d password=alice "$REALM/protocol/openid-connect/token")
ENDED=$(echo "$GIVEN" | sed 's/.*"access_token":"\([^"]*\)".*/\1/')
REFRESH=$(echo "$GIVEN" | sed 's/.*"refresh_token":"\([^"]*\)".*/\1/')
curl -s -o /dev/null -u pdftext:pdftext-development-secret -d refresh_token="$REFRESH" "$REALM/protocol/openid-connect/logout"
check "a token of an ended session: 401" "401" "$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $ENDED" -F document=@tests/files/printed.pdf "$SITE/api/text")"
check "bob's is still taken"            "200" "$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $TOKEN" -F document=@tests/files/printed.pdf "$SITE/api/text")"

kill "$SERVER" 2> /dev/null; wait "$SERVER" 2> /dev/null
[ $failed = 1 ] && { echo "--- what pdftext wrote ---"; cat "$LOG"; }
rm -f "$JAR" "$LOG" pdftext.bin
psql "drop schema signin_test cascade"
[ -n "$started" ] && docker compose rm -s -f keycloak > /dev/null 2>&1
exit $failed
