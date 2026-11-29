-- schreibt GoldFlipExport im Format des Spiels (mit "-- [n]"-Kommentaren)
return function(ex, path)
  local function q(str) return '"' .. str:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\n', '\\n') .. '"' end
  local function ser(v, ind)
    local t = type(v)
    if t == "string" then return q(v) elseif t == "number" or t == "boolean" then return tostring(v) end
    local lines, pad = { "{" }, string.rep("\t", ind + 1)
    local n = #v
    for i = 1, n do lines[#lines + 1] = pad .. ser(v[i], ind + 1) .. ", -- [" .. i .. "]" end
    local keys = {}
    for k in pairs(v) do if not (type(k) == "number" and k >= 1 and k <= n and k % 1 == 0) then keys[#keys + 1] = k end end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(keys) do
      local kk = type(k) == "string" and ("[" .. q(k) .. "]") or ("[" .. tostring(k) .. "]")
      lines[#lines + 1] = pad .. kk .. " = " .. ser(v[k], ind + 1) .. ","
    end
    lines[#lines + 1] = string.rep("\t", ind) .. "}"
    return table.concat(lines, "\n")
  end
  local f = io.open(path, "w")
  f:write("\nGoldFlipExport = " .. ser(ex, 0) .. "\n")
  f:close()
end
