#!/usr/bin/env bash
# method-library-nopython.sh — the method library decision when python3 is missing
# (WP-608 F38). Sourced by setup.sh [4c] and update.sh step 6c2; the full logic lives in
# scripts/method-library-connection.py, this file only keeps a decline effective and tells the
# truth about the file: it never records a decision and never adds the library.
#
#   method_library_without_python <workspace> <mcp-file> <origin>
#     origin: install  — first install, the file was just written from the template
#             template — the file was rewritten from the template over an earlier one
#             own      — the person's existing file
#
# Declined (state file or method_library: false in params.yaml), or a template file over an
# earlier one with no recorded acceptance → the library entry and the gateway header are removed
# with jq; without jq the person gets the exact entries to delete. A first install keeps the
# library and shows the one-time notice. Otherwise the message says whether the library is in
# the file and what to do.

method_library_without_python() {
    local workspace="$1" mcp_file="$2" origin="$3"
    local state="$workspace/.claude/state/method-library.json"
    local url="https://open.aisystant.com/mcp" decision="not_asked" present=false tmp mode

    [ -f "$mcp_file" ] || return 0
    if [ -f "$state" ]; then
        decision=$(sed -n 's/.*"decision"[[:space:]]*:[[:space:]]*"\([a-z_]*\)".*/\1/p' "$state" | head -1)
        [ -n "$decision" ] || decision="not_asked"
    fi
    if [ -f "$workspace/params.yaml" ] \
       && grep -Eiq "^[[:space:]]*method_library[[:space:]]*:[[:space:]]*[\"']?(false|no|off)[\"']?[[:space:]]*(#.*)?$" "$workspace/params.yaml"; then
        decision="declined"
    fi
    grep -qF "$url" "$mcp_file" 2>/dev/null && present=true

    if [ "$decision" = declined ] || { [ "$origin" = template ] && [ "$decision" != accepted ]; }; then
        $present || return 0
        if [ -L "$mcp_file" ] || ! command -v jq >/dev/null 2>&1; then
            echo "  ⚠ Библиотека методов: нет python3 и jq (или .mcp.json — ярлык), убрать её автоматически нельзя."
            echo "    Удалите вручную из $mcp_file сервер с адресом $url"
            echo "    и заголовок X-IWE-Method-Library из записи iwe-knowledge."
            return 0
        fi
        mode=$(stat -c '%a' "$mcp_file" 2>/dev/null || stat -f '%Lp' "$mcp_file" 2>/dev/null) || mode=""
        tmp=$(mktemp "${mcp_file}.ml.XXXXXX") || { echo "  ✗ Библиотека методов: не удалось создать временный файл"; return 0; }
        if jq --arg url "$url" '
            .mcpServers |= with_entries(select((.key == "method-library"
                or (((.value | type) == "object") and ((.value.url // "") | rtrimstr("/")) == $url)) | not))
            | if (.mcpServers["iwe-knowledge"] | type) == "object" and (.mcpServers["iwe-knowledge"].headers | type) == "object"
              then .mcpServers["iwe-knowledge"].headers |= del(."X-IWE-Method-Library")
                   | if .mcpServers["iwe-knowledge"].headers == {} then .mcpServers["iwe-knowledge"] |= del(.headers) else . end
              else . end' "$mcp_file" > "$tmp" 2>/dev/null \
           && { [ -z "$mode" ] || chmod "$mode" "$tmp"; } && mv "$tmp" "$mcp_file"; then
            if [ "$decision" = declined ]; then
                echo "  ✓ .mcp.json: библиотека методов убрана по вашему решению (без python3, через jq)"
            else
                echo "  ○ .mcp.json: библиотека методов из шаблона не добавлена — решения нет, а спросить без python3 нельзя"
            fi
        else
            rm -f "$tmp"
            echo "  ✗ Библиотека методов: не удалось разобрать $mcp_file, подключение не убрано"
        fi
        return 0
    fi

    if $present; then
        if [ "$origin" = install ]; then
            echo "  ℹ Библиотека методов (method-library → $url) — открытый сервер без входа: помощник"
            echo "    ищет в нём способ действия под ваше затруднение и читает карточку метода."
        fi
        echo "  ○ Библиотека методов в .mcp.json; без python3 решение не записано."
        echo "    Текст поискового запроса уходит на её сервер и в OpenAI; сервер видит сетевой адрес и время."
        echo "    Отказаться: method_library: false в params.yaml (или удалите запись с адресом $url из .mcp.json)."
    else
        echo "  ○ Библиотека методов не подключена; подключить можно после установки python3 командой"
        echo "    python3 <папка шаблона>/scripts/method-library-connection.py accept --workspace \"$workspace\""
    fi
    return 0
}
