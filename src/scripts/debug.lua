local DebugClass = Glu.glass.register({
  name = "debug",
  class_name = "DebugClass",
  dependencies = { "colour" },
  setup = function(___, self)
    -- lua_getstack takes a C int. A level past it wraps round onto a real
    -- frame, so anything larger is treated as off the end of the stack.
    local MAX_LEVEL = 2 ^ 31 - 1

    local function is_whole(number)
      return number == math.floor(number)
    end

    local function tag(rgb)
      return string.format("<%d,%d,%d>", rgb[1], rgb[2], rgb[3])
    end

    local function to_rgb(colour, argument_index)
      ___.v.type(colour, "string|table", argument_index, false)

      if type(colour) == "string" then
        local rgb = color_table[colour]
        ___.v.test(type(rgb) == "table", colour, argument_index, false)

        return rgb
      end

      ___.v.rgb_table(colour, argument_index, false)
      ___.v.test(
        is_whole(colour[1]) and is_whole(colour[2]) and is_whole(colour[3]),
        table.concat(colour, ","), argument_index, false
      )

      return colour
    end

    local BUILT_IN = { colour = "beige" }

    -- What a call falls back on for the options it leaves out. Held for the
    -- life of this glass, so each Glu instance keeps its own.
    local defaults = { colour = BUILT_IN.colour }

    -- Both entry points call this as a plain statement, never as a tail
    -- call, so the stack always reads: 1 this function, 2 the entry point,
    -- 3 whoever called it.
    local function write(text, opts)
      ___.v.type(text, "string", 1, false)
      ___.v.type(opts, "table", 2, true)

      opts = opts or {}

      local skip = opts.skip
      if skip == nil then skip = 0 end
      ___.v.type(skip, "number", 2, false)
      ___.v.test(skip >= 0 and skip < math.huge and is_whole(skip), skip, 2, false)

      local colour = opts.colour
      if colour == nil then colour = defaults.colour end

      local rgb = to_rgb(colour, 2)
      local shade = ___.colour.lighten_or_darken(rgb, rgb, 85)

      local level = 3 + skip
      local info = level <= MAX_LEVEL and debug.getinfo(level, "nl") or nil

      -- A frame lost to a tail call reports an empty name and line -1, as
      -- does the line of a C function.
      local caller = info and info.name
      if not caller or caller == "" then caller = "unknown" end

      local line = info and info.currentline or -1
      if line < 0 then line = "???" end

      if text:sub(-1) ~= "\n" then text = text .. "\n" end

      local text_tag, shade_tag = tag(rgb), tag(shade)

      decho(string.format("%s(%s%s%s:%s%s%s)<r> %s",
        shade_tag,
        text_tag, caller,
        shade_tag,
        text_tag, line,
        shade_tag,
        text
      ))
    end

    --- Echoes a debugging message to the main window, prefixed with the name
    --- and line of the function that called it, as `(caller:line) message`.
    --- The message is passed to `decho`, so it may carry its own colour tags.
    --- A newline is added when the message does not already end in one.
    ---
    --- The glass is callable, so `debug(text, opts)` is the same as
    --- `debug.print(text, opts)`.
    ---
    --- The caller shows as `unknown` when the function has no name, and the
    --- line as `???` when there is none to report, such as when `skip` runs
    --- past the top of the stack.
    ---
    --- Available options are:
    --- - colour: a `color_table` name, or an RGB table of three whole numbers
    ---   from 0 to 255. (Defaults to "beige", or to the colour given to
    ---   `set_defaults`)
    --- - skip: how many extra callers to step over, for use inside a wrapper
    ---   that should report its own caller. (Defaults to 0)
    ---
    ---@example
    --- ```lua
    --- local function load_room()
    ---   debug("room loaded")
    ---   -- (load_room:2) room loaded
    ---
    ---   debug("checking exits", { colour = "maroon" })
    ---   debug("checking exits", { colour = { 80, 140, 200 } })
    --- end
    ---
    --- -- In a wrapper, skip the wrapper itself.
    --- local function log(text)
    ---   debug(text, { skip = 1 })
    --- end
    ---
    --- local function load_map()
    ---   log("map loaded")
    ---   -- (load_map:2) map loaded
    --- end
    --- ```
    ---@param text string The message to echo.
    ---@param opts table Options for the message. (Optional)
    function self.print(text, opts)
      write(text, opts)
    end

    --- Sets the options that `print` falls back on when a call leaves them
    --- out, for as long as this Glu instance lives. An option given to a call
    --- still wins over its default.
    ---
    --- Each call replaces the defaults as a whole, so an option left out here
    --- goes back to its built-in value, and `set_defaults({})` restores them
    --- all.
    ---
    --- Available defaults are:
    --- - colour: a `color_table` name, or an RGB table of three whole numbers
    ---   from 0 to 255. (Built-in value is "beige")
    ---
    --- `skip` describes a single call site, so it cannot be given a default.
    ---
    ---@example
    --- ```lua
    --- debug.set_defaults({ colour = "maroon" })
    ---
    --- debug("room loaded")
    --- -- in maroon
    ---
    --- debug("no exits", { colour = "orange" })
    --- -- in orange
    --- ```
    ---@param opts table The defaults to hold.
    function self.set_defaults(opts)
      ___.v.type(opts, "table", 1, false)

      for option in pairs(opts) do
        ___.v.test(BUILT_IN[option] ~= nil, tostring(option), 1, false)
      end

      local colour = opts.colour
      if colour == nil then colour = BUILT_IN.colour end
      to_rgb(colour, 1)

      -- Keep our own copy, so later changes to the caller's table stay theirs.
      if type(colour) == "table" then
        colour = { colour[1], colour[2], colour[3] }
      end

      defaults = { colour = colour }
    end

    -- Set here rather than with the `call` option, whose wrapper tail-calls
    -- its target and would put the caller at a different level from print.
    getmetatable(self).__call = function(_, text, opts)
      write(text, opts)
    end
  end
})
