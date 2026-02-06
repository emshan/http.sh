# http.sh

Bash with HTTP blocks. Write curl requests inline with shell scripts.

## Install

```bash
make install
```

## Usage

```bash
#!/usr/bin/env http.sh

BASE_URL="https://api.example.com"

@curl
GET ${BASE_URL}/users
Authorization: Bearer ${TOKEN}
@end

echo "Status: $HTTP_STATUS"
echo "Body: $HTTP_BODY"

if [ "$HTTP_STATUS" = "200" ]; then
    echo "$HTTP_BODY" | jq '.users[0].name'
fi

@curl
POST ${BASE_URL}/login
Content-Type: application/json

{"username": "admin", "password": "secret"}
@end
```

## Variables

After each `@curl` block:

| Variable | Description |
|----------|-------------|
| `$HTTP_STATUS` | Response status code |
| `$HTTP_BODY` | Response body |
| `$HEADERS` | All response headers |
| `$HEADER_*` | Individual headers (e.g. `$HEADER_CONTENT_TYPE`) |
| `$DUMP_REQ` | Request dump (method, headers) |
| `$DUMP_RES` | Response dump (status, headers) |
| `$DUMP` | Full dump (request + response) |

## Curl flags

Pass flags directly to curl:

```bash
@curl -v
GET https://example.com
@end
```

The `-v` flag prints the request/response dump to stderr.

## Neovim

```lua
require("http-sh").setup()
```

- `:HttpExec` - execute block under cursor
- `<leader>hx` - execute block (normal) or selection (visual)
