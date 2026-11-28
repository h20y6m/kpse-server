#!/usr/bin/env texlua

-- ---------------------------------------------------------------------
-- debug
-- ---------------------------------------------------------------------
local debug = false

function debug_writeln(...)
  if debug then
    io.stderr:write("kpse-server: debug: ")
    for i = 1, select("#", ...) do
      io.stderr:write(tostring(select(i, ...)))
    end
    io.stderr:write("\n")
  end
end

-- ---------------------------------------------------------------------
-- JSON
-- ---------------------------------------------------------------------
local json = {}

json.null = {}

function json.object(t)
  return setmetatable(t or {}, { __json_type = "object" })
end

function json.array(t)
  return setmetatable(t or {}, { __json_type = "array" })
end

local function json_parse(s)
  local pos = 1
  local len = #s

  local function peek()
    return s:sub(pos, pos)
  end
  local function skip()
    pos = pos + 1
  end
  local function read()
    local c = s:sub(pos, pos)
    pos = pos + 1
    return c
  end

  local function is_whitespace(c)
    return c == "\t" or c == "\n" or c == "\r" or c == " "
  end
  local function skip_whitespace()
    while is_whitespace(peek()) do
      pos = pos + 1
    end
  end

  local function read_expect(c)
    if read() ~= c then
      error("Expected '" .. c .. "' at " .. (pos - 1))
    end
  end

  -- string
  local function parse_string()
    local start_pos = pos

    read_expect("\"")

    local parts = {}

    while pos <= len do
      local c = read()

      if c == "\"" then
        return table.concat(parts)
      elseif c == "\\" then
        local e = read()

        local ESCAPE_TABLE = {
          ["\""] = "\"",
          ["\\"] = "\\",
          ["b"] = "\b",
          ["f"] = "\f",
          ["n"] = "\n",
          ["r"] = "\r",
          ["t"] = "\t",
        }
        if ESCAPE_TABLE[e] ~= nil then
          parts[#parts + 1] = ESCAPE_TABLE[e]
        elseif e == "u" then
          local u = s:sub(pos, pos + 3)
          if not u:match("^%x%x%x%x$") then
            error("Invalid unicode escape at " .. (pos - 2))
          end
          pos = pos + 4
          local uc = tonumber(u, 16)

          if uc >= 0xD800 and uc <= 0xDBFF then
            if s:sub(pos, pos + 1) == "\\u" then
              local u2 = s:sub(pos + 2, pos + 5)
              if u2:match("^%x%x%x%x$") then
                uc2 = tonumber(u, 16)
                if uc2 >= 0xDC00 and uc2 <= 0xDFFF then
                  pos = pos + 6
                  uc = 0x10000 + (uc - 0xD800) * 0x400 + (uc2 - 0xDC00)
                end
              end
            end
          end

          parts[#parts + 1] = utf8.char(uc)
        else
          error("Invalid escape at " .. (pos - 1))
        end
      else
        if string.byte(c) < 0x20 then
          error("Control character in string at " .. (pos - 2))
        end
        parts[#parts + 1] = c
      end
    end

    error("Unterminated string at " .. start_pos)
  end

  -- number
  local function parse_number()
    local start_pos = pos

    if peek() == "-" then
      pos = pos + 1
    end

    if peek() == "0" then
      pos = pos + 1
    else
      if not peek():match("[1-9]") then
        error("Invalid number at " .. start_pos)
      end
      pos = pos + 1

      while peek():match("%d") do
        pos = pos + 1
      end
    end

    -- fraction part
    if peek() == "." then
      pos = pos + 1

      if not peek():match("%d") then
        error("Invalid number (fraction) at " .. start_pos)
      end
      pos = pos + 1

      while peek():match("%d") do
        pos = pos + 1
      end
    end

    -- exponent part
    if peek() == "e" or peek() == "E" then
      pos = pos + 1
      
      if peek() == "+" or peek() == "-" then
        pos = pos + 1
      end

      if not peek():match("%d") then
        error("Invalid number (exponent) at " .. start_pos)
      end
      pos = pos + 1

      while peek():match("%d") do
        pos = pos + 1
      end
    end

    local value = tonumber(s:sub(start_pos, pos - 1))

    -- check fail, nan, inf, -inf
    if not value or value ~= value or value == math.huge or value == -math.huge then
      error("Number out of range at " .. start_pos)
    end

    return value
  end

  -- local function parse_value()
  local parse_value

  -- array
  local function parse_array()
    read_expect("[")
    skip_whitespace()

    local ary = json.array({})

    if peek() == "]" then
      pos = pos + 1
      return ary
    end

    while true do
      ary[#ary + 1] = parse_value()
      skip_whitespace()

      if peek() == "]" then
        pos = pos + 1
        return ary
      end

      if read() ~= "," then
        error("Expected ',' or ']' at " .. (pos - 1))
      end

      skip_whitespace()
    end
  end

  -- object
  local function parse_object()
    read_expect("{")
    skip_whitespace()

    local obj = json.object({})

    if peek() == "}" then
      pos = pos + 1
      return obj
    end

    while true do
      if peek() ~= '"' then
        error("Expected object key at " .. pos)
      end

      local key = parse_string()
      skip_whitespace()

      read_expect(":")
      skip_whitespace()

      obj[key] = parse_value()
      skip_whitespace()

      if peek() == "}" then
        pos = pos + 1
        return obj
      end

      if read() ~= "," then
        error("Expected ',' or '}' at " .. (pos - 1))
      end

      skip_whitespace()
    end
  end

  -- local function parse_value()
  parse_value = function()
    skip_whitespace()

    local c = peek()

    if c == "{" then
      return parse_object()
    elseif c == "[" then
      return parse_array()
    elseif c == "-" or c:match("%d") then
      return parse_number()
    elseif c == "\"" then
      return parse_string()
    elseif s:sub(pos, pos + 3) == "true" then
      pos = pos + 4
      return true
    elseif s:sub(pos, pos + 4) == "false" then
      pos = pos + 5
      return true
    elseif s:sub(pos, pos + 3) == "null" then
      pos = pos + 4
      return json.null
    else
      error("Unexpected token at " .. pos)
    end
  end

  local value = parse_value()
  skip_whitespace()

  if pos <= len then
    error("Unexpected trailing data at " .. pos)
  end

  return value
end

function json.loads(s)
  return json_parse(s)
end

function json.null_if_nil(v)
  if v == nil then
    return json.null
  end
  return v
end

function json.is_null(v)
  return v == nil or v == json.null
end

function json.is_object(t)
  local mt = getmetatable(t)
  local json_type = mt and mt.__json_type
  -- If `__json_type` is present, use it for the determination.
  if json_type ~= nil then
    return json_type == "object"
  end
  -- If all keys are strings, treat it as an object.
  for k, _ in pairs(t) do
    if type(k) ~= "string" then
      return false
    end
  end
  return true
end

function json.is_array(t)
  local mt = getmetatable(t)
  local json_type = mt and mt.__json_type
  -- If `__json_type` is present, use it for the determination.
  if json_type ~= nil then
    return json_type == "array"
  end
  -- If all keys are integer, treat it as an object.
  for k, _ in pairs(t) do
    if type(k) ~= "number" or math.type(k) ~= "integer" then
      return false
    end
  end
  return true
end

local function json_format(v)
  local function format_string(s)
    r = string.gsub(s, "[\"\\\000-\031]", function(match)
      local ESCAPE_TABLE = {
        ["\""] = "\\\"",
        ["\\"] = "\\\\",
        ["\b"] = "\\b",
        ["\f"] = "\\f",
        ["\n"] = "\\n",
        ["\r"] = "\\r",
        ["\t"] = "\\t",
      }
      if ESCAPE_TABLE[match] ~= nil then
        return ESCAPE_TABLE[match]
      else
        return string.format("\\u%04X", string.byte(match))
      end
    end)
    return "\"" .. r .. "\""
  end

  local mt = getmetatable(v)
  local __json_type = mt and mt.__json_type

  if json.is_null(v) then
    return "null"
  elseif type(v) == "number" then
    if math.type(v) == "integer" or v == 0.0 then
      return tostring(v)
    elseif v ~= v or v == math.huge or v == -math.huge then
      error("The value '"..v.."' is not allowed in JSON")
    else
      return string.format("%.17g", v)
    end
  elseif type(v) == "boolean" then
    if v then
      return "true"
    else
      return "false"
    end
  elseif type(v) == "string" then
    return format_string(v)
  elseif json.is_array(v) then
    local parts = {}
    for i = 1, #v do
      parts[#parts + 1] = json_format(v[i])
    end
    return "[" .. table.concat(parts, ",") .. "]"
  elseif json.is_object(v) then
    local parts = {}
    for k, v in pairs(v) do
      parts[#parts + 1] = format_string(k) .. ":" .. json_format(v)
    end
    return "{" .. table.concat(parts, ",") .. "}"
  else
    error("Unknown object type " .. type(v))
  end
end

function json.dumps(obj)
  return json_format(obj)
end

-- ---------------------------------------------------------------------
-- End of JSON
-- ---------------------------------------------------------------------


-- ---------------------------------------------------------------------
-- RPC
-- ---------------------------------------------------------------------

local rpc = {}

local function rpc_make_error(code, message, data)
  return {
    code = code,
    message = message,
    data = data,
  }
end
local function rpc_make_parse_error(data)
  return rpc_make_error(-32700, "Parse error", data)
end
local function rpc_make_invalid_request(data)
  return rpc_make_error(-32600, "Invalid Request", data)
end
local function rpc_make_method_not_found(data)
  return rpc_make_error(-32601, "Method not found", data)
end
local function rpc_make_invalid_params(data)
  return rpc_make_error(-32602, "Invalid params", data)
end
local function rpc_make_internal_error(data)
  return rpc_make_error(-32603, "Internal error", data)
end

function rpc.success(result)
  return true, json.null_if_nil(result)
end

function rpc.error(code, message, data)
  return false, rpc_make_error(code, message, data)
end

function rpc.method_not_found(data)
  return false, rpc_make_method_not_found(data)
end

function rpc.invalid_params(data)
  return false, rpc_make_invalid_params(data)
end

function rpc.internal_error(data)
  return false, rpc_make_internal_error(data)
end

local function rpc_parse_error(data)
  return false, rpc_make_parse_error(data)
end
local function rpc_invalid_request(data)
  return false, rpc_make_invalid_request(data)
end
local function rpc_internal_error(data)
  return false, rpc_make_internal_error(data)
end

local function rpc_parse(line)
  local ok, req_or_err = pcall(json.loads, line)
  if not ok then
    return rpc_parse_error(req_or_err)
  end

  local req = req_or_err

  if req.jsonrpc ~= "2.0" then
    return rpc_invalid_request()
  end

  if type(req.method) ~= "string" then
    return rpc_invalid_request()
  end

  if type(req.id) ~= "string" and type(req.id) ~= "number" and req.id ~= json.null and req.id ~= nil then
    return rpc_invalid_request()
  end

  return true, req
end

local function rpc_response(id, result, error)
  return json.dumps({
    jsonrpc = "2.0",
    result = result,
    error = error,
    id = id or json.null,
  })
end

local function rpc_handle(line, dispatch)
  local ok, req_or_err = rpc_parse(line)
  if not ok then
    debug_writeln("rpc_handle: fail rpc_parse: ", req_or_err)
    return rpc_response(json.null, nil, req_or_err)
  end
  local reqest = req_or_err

  if reqest.id == nil then
    -- ignore notifications
    debug_writeln("rpc_handle: ignore notifications")
    return nil
  end

  local pcall_ok, ok_or_pcall_err, res_or_err = pcall(dispatch, reqest.method, reqest.params)

  if not pcall_ok then
    debug_writeln("rpc_handle: fail pcall dispatch: ", ok_or_pcall_err)
    return rpc_response(reqest.id, nil, rpc_make_internal_error(ok_or_pcall_err))
  end

  if not ok_or_pcall_err then
    debug_writeln("rpc_handle: dispatch returns error")
    return rpc_response(reqest.id, nil, res_or_err)
  end

  return rpc_response(reqest.id, res_or_err, nil)
end

function rpc.handle(line, dispatch)
  return rpc_handle(line, dispatch)
end

-- ---------------------------------------------------------------------
-- main
-- ---------------------------------------------------------------------

local progname = "kpsewhich"

-- progname option
if arg[1] and arg[1]:match("^%-?%-progname=") then
  progname = arg[1]:sub(arg[1]:find("=") + 1)
elseif arg[1] and arg[1]:match("^%-?%-progname$") and arg[2] then
  progname = arg[2]
end

-- init kpathse
kpse.set_program_name("kpsewhich", progname)

-- ---------------------------------------------------------------------
-- kpse method dispatch
-- ---------------------------------------------------------------------

local function kpse_method_dispatch(method, params)
  if method == "ping" then
    return rpc.success("pong")
  end

  if method == "find_file" then
    local filename = nil
    local ftype = nil
    local mustexist = nil
    local dpi = nil

    if type(params) == "string" then
      filename = params
    elseif json.is_object(params) then
      filename = params.filename
      if type(filename) ~= "string" then
        return rpc.invalid_params({ param = "filename", message = "'filename' must be string" })
      end
      if params.ftype ~= nill then
        ftype = params.ftype
        if type(ftype) ~= "string" then
          return rpc.invalid_params({ param = "ftype", message = "'ftype' must be string" })
        end
      end
      if params.mustexist ~= nill then
        mustexist = params.mustexist
        if type(mustexist) ~= "boolean" then
          return rpc.invalid_params({ param = "mustexist", message = "'mustexist' must be boolean" })
        end
      end
      if params.dpi ~= nill then
        dpi = params.dpi
        if type(dpi) ~= "number" then
          return rpc.invalid_params({ param = "dpi", message = "'dpi' must be number" })
        end
        if ftype == nil then
          return rpc.invalid_params({ param = "dpi", message = "'dpi' must be used with 'ftype'" })
        end
        if mustexist ~= nil then
          return rpc.invalid_params({ param = "dpi", message = "'dpi' must not be used with 'mustexist'" })
        end
      end
    elseif json.is_array(params) then
      if #params == 1 and type(params[1]) == "string" then
        filename = params[1]
      elseif #params == 2 and type(params[1]) == "string" and type(params[2]) == "string" then
        filename = params[1]
        ftype    = params[2]
      elseif #params == 2 and type(params[1]) == "string" and type(params[2]) == "boolean" then
        filename  = params[1]
        mustexist = params[2]
      elseif #params == 3 and type(params[1]) == "string" and type(params[2]) == "string" and type(params[3]) == "boolean" then
        filename  = params[1]
        ftype     = params[2]
        mustexist = params[3]
      elseif #params == 3 and type(params[1]) == "string" and type(params[2]) == "string" and type(params[3]) == "number" then
        filename = params[1]
        ftype    = params[2]
        dpi      = params[3]
      else
        return rpc.invalid_params({ param = "params", message = "parameters did not match" })
      end
    else
      return rpc.invalid_params({ param = "params", message = "unexpected 'params' type" })
    end

    if #filename == 0 then
      return rpc.invalid_params({ param = "filename", message = "'filename' must be non-empty string" })
    end
    if ftype ~= nil and #ftype == 0 then
      return rpc.invalid_params({ param = "ftype", message = "'ftype' must be non-empty string" })
    end

    local result
    if ftype ~= nil and dpi ~= nil then
      result = kpse.find_file(filename, ftype, dpi)
    elseif ftype ~= nil and mustexist ~= nil then
      result = kpse.find_file(filename, ftype, mustexist)
    elseif mustexist ~= nil then
      result = kpse.find_file(filename, mustexist)
    elseif ftype ~= nil then
      result = kpse.find_file(filename, ftype)
    else
      result = kpse.find_file(filename)
    end

    return rpc.success(result)
  end -- find_file

  if method == "lookup" then
    local filename = nil
    local options = {}

    if type(params) == "string" then
      filename = params
    elseif json.is_object(params) then
      filename = params.filename
      options  = params.options
      if type(filename) ~= "string" then
        return rpc.invalid_params({ param = "filename", message = "'filename' must be string" })
      end
      if not json.is_object(options) then
        return rpc.invalid_params({ param = "options", message = "'options' must be object" })
      end
    elseif json.is_array(params) then
      if #params == 2 and type(params[1]) == "string" and json.is_object(params[2]) then
        filename = params[1]
        options  = params[2]
      else
        return rpc.invalid_params({ param = "params", message = "parameters did not match" })
      end
    else
      return rpc.invalid_params({ param = "params", message = "unexpected 'params' type" })
    end

    if #filename == 0 then
      return rpc.invalid_params({ param = "filename", message = "'filename' must be non-empty string" })
    end

    local function is_all_string_array(array)
    end
    local OPTIONS_KEY_TYPE = {
      debug     = "number",
      format    = "string",
      dpi       = "number",
      path      = "string",
      all       = "boolean",
      mustexist = "boolean",
      mktexpk   = "boolean",
      mktextex  = "boolean",
      mktexmf   = "boolean",
      mktextfm  = "boolean",
      subdir    = function(v) 
        if type(v) == "string" then
          return true
        end 
        if not json.is_array(v) then
          return false, "must be string or string array"
        end
        for i = 1, #v do
          if type(v[i]) ~= "string" then
            return false, "must be string or string array"
          end
        end
        return true
      end,
    }

    for k, v in pairs(options) do
      local t = OPTIONS_KEY_TYPE[k]
      if not t then
        return rpc.invalid_params({ param = "options", message = "key '"..k.."' is not alowed" })
      elseif type(t) == "string" then
        if type(v) ~= t then
          return rpc.invalid_params({ param = "options", message = "key '"..k.."' must be "..t })
        end
      elseif type(t) == "function" then
        local ok, msg = t(v)
        if not ok then
          return rpc.invalid_params({ param = "options", message = "key '"..k.."' "..msg })
        end
      else
        return rpc.internal_error()
      end
    end

    result = json.array({ kpse.lookup(filename, options) })

    return rpc.success(result)
  end -- lookup

  if method == "readable_file" then
    local name = nil

    if type(params) == "string" then
      name = params
    elseif json.is_object(params) then
      name = params.name
      if type(name) ~= "string" then
        return rpc.invalid_params({ param = "name", message = "'name' must be string" })
      end
    elseif json.is_array(params) then
      if #params == 1 and type(params[1]) == "string" then
        name = params[1]
      else
        return rpc.invalid_params({ param = "params", message = "parameters did not match" })
      end
    else
      return rpc.invalid_params({ param = "params", message = "unexpected 'params' type" })
    end

    if #name == 0 then
      return rpc.invalid_params({ param = "name", message = "'filename' must be non-empty string" })
    end

    return rpc.success(kpse.readable_file(name))
  end -- readable_file

  if method == "expand_path" or method == "expand_var" or method == "expand_braces" then
    local s;
    if type(params) == "string" then
      s = params
    elseif json.is_array(params) and #params == 1 and type(params[1]) == "string" then
      s = params[1]
    else
      return rpc.invalid_params({ param = "params", message = "parameter must be single string" })
    end
    if method == "expand_path" then
      return rpc.success(kpse.expand_path(s))
    elseif method == "expand_var" then
      return rpc.success(kpse.expand_var(s))
    elseif method == "expand_braces" then
      return rpc.success(kpse.expand_braces(s))
    else
      return rpc.internal_error()
    end
  end -- expand_path, expand_var, expand_braces

  if method == "in_name_ok" or method == "in_name_ok_silent_extended" or method == "out_name_ok" or method == "out_name_ok_silent_extended" then
    local fname = nil

    if type(params) == "string" then
      fname = params
    elseif json.is_object(params) then
      fname = params.fname
      if type(fname) ~= "string" then
        return rpc.invalid_params({ param = "fname", message = "'fname' must be string" })
      end
    elseif json.is_array(params) then
      if #params == 1 and type(params[1]) == "string" then
        fname = params[1]
      else
        return rpc.invalid_params({ param = "params", message = "parameters did not match" })
      end
    else
      return rpc.invalid_params({ param = "params", message = "unexpected 'params' type" })
    end

    if #fname == 0 then
      return rpc.invalid_params({ param = "fname", message = "'fname' must be non-empty string" })
    end

    if method == "in_name_ok" then
      result = kpse.in_name_ok(fname)
    elseif method == "in_name_ok_silent_extended" then
      result = kpse.in_name_ok_silent_extended(fname)
    elseif method == "out_name_ok" then
      result = kpse.out_name_ok(fname)
    elseif method == "out_name_ok_silent_extended" then
      result = kpse.out_name_ok_silent_extended(fname)
    else
      return rpc.internal_error()
    end

    return rpc.success(result)
  end -- in_name_ok, in_name_ok_silent_extended, out_name_ok, out_name_ok_silent_extended

  if method == "show_path" then
    local ftype = nil

    if type(params) == "string" then
      ftype = params
    elseif json.is_object(params) then
      ftype = params.ftype
      if type(ftype) ~= "string" then
        return rpc.invalid_params({ param = "ftype", message = "'ftype' must be string" })
      end
    elseif json.is_array(params) then
      if #params == 1 and type(params[1]) == "string" then
        ftype = params[1]
      else
        return rpc.invalid_params({ param = "params", message = "parameters did not match" })
      end
    else
      return rpc.invalid_params({ param = "params", message = "unexpected 'params' type" })
    end

    if #ftype == 0 then
      return rpc.invalid_params({ param = "ftype", message = "'ftype' must be non-empty string" })
    end

    return rpc.success(kpse.show_path(ftype))
  end -- show_path

  if method == "var_value" then
    if type(params) == "string" then
      s = params
    elseif json.is_array(params) and #params == 1 and type(params[1]) == "string" then
      s = params[1]
    else
      return rpc.invalid_params({ param = "params", message = "parameter must be single string" })
    end
    if #s == 0 then
      return rpc.invalid_params({ param = "params", message = "parameter must be non-empty string" })
    end
    return rpc.success(kpse.var_value(s))
  end -- var_value

  if method == "version" then
    return rpc.success(kpse.version())
  end

  return rpc.method_not_found({ method = method })
end

-- ---------------------------------------------------------------------
-- main server loop
-- ---------------------------------------------------------------------

while true do
  local line = io.read("*l")
  if not line then
    break
  end

  debug_writeln("<-- ", line)

  local output = rpc.handle(line, kpse_method_dispatch)

  if output ~= nil then
    debug_writeln("--> ", output)

    io.write(output, "\n")
    io.flush()
  end
end
