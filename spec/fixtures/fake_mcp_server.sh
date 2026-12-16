#!/bin/sh
# A stand-in MCP server for (creme mcp-client)'s specs: answers by method and tool name, one JSON line each.
# Strict as the MCP SDK: an empty object sent as [] (capabilities, params, arguments) is an invalid request.
# With FAKE_MCP_IGNORE_TERM set it ignores SIGTERM, as some servers do.
[ -n "$FAKE_MCP_IGNORE_TERM" ] && trap '' TERM
while IFS= read -r line; do
  id=$(printf '%s' "$line" | sed -n 's/.*"id":\([0-9]*\).*/\1/p')
  case "$line" in
    *'"capabilities":[]'*|*'"params":[]'*|*'"arguments":[]'*)
      echo "{\"jsonrpc\":\"2.0\",\"id\":$id,\"error\":{\"code\":-32602,\"message\":\"Invalid request parameters\"}}" ;;
    *'"method":"initialize"'*)
      echo "{\"jsonrpc\":\"2.0\",\"id\":$id,\"result\":{\"protocolVersion\":\"2024-11-05\",\"capabilities\":{}}}" ;;
    *'"method":"notifications/initialized"'*) ;;
    *'"method":"tools/list"'*)
      echo '{"jsonrpc":"2.0","method":"notifications/message","params":{"level":"info"}}'
      echo "{\"jsonrpc\":\"2.0\",\"id\":$id,\"result\":{\"tools\":[{\"name\":\"echo\"},{\"name\":\"boom\"}]}}" ;;
    *'"name":"echo"'*)
      echo "{\"jsonrpc\":\"2.0\",\"id\":$id,\"result\":{\"content\":[{\"type\":\"text\",\"text\":\"{\\\"n\\\":1}\"}]}}" ;;
    *'"name":"wrapped"'*)
      echo "{\"jsonrpc\":\"2.0\",\"id\":$id,\"result\":{\"content\":[],\"structuredContent\":{\"result\":\"[1,2]\"}}}" ;;
    *'"name":"plain"'*)
      echo "{\"jsonrpc\":\"2.0\",\"id\":$id,\"result\":{\"content\":[{\"type\":\"text\",\"text\":\"hello\"}]}}" ;;
    *'"name":"boom"'*)
      echo "{\"jsonrpc\":\"2.0\",\"id\":$id,\"result\":{\"isError\":true,\"content\":[{\"type\":\"text\",\"text\":\"no such issue\"}]}}" ;;
    *'"name":"bad"'*)
      echo "{\"jsonrpc\":\"2.0\",\"id\":$id,\"error\":{\"code\":-32602,\"message\":\"unknown tool\"}}" ;;
    *'"name":"slow"'*) sleep 3 ;;
    *'"name":"quit"'*) exit 0 ;;
  esac
done
# Ignoring SIGTERM also means staying up after stdin closes, until killed.
[ -n "$FAKE_MCP_IGNORE_TERM" ] && while :; do sleep 1; done
exit 0
