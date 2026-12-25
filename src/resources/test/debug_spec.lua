describe("debug module", function()
  local g
  local real_decho, output
  local real_colours = {}

  -- Known values, so the expectations do not lean on Mudlet's palette.
  -- beige is pinned as well, which shows the default is looked up by name.
  local COLOURS = {
    beige = { 240, 230, 200 },
    __glu_debug_light = { 250, 240, 230 },
    __glu_debug_dark = { 20, 30, 40 },
  }
  local BEIGE_SHADE = { 155, 145, 115 }

  local function expected(caller, line, rgb, shade, text)
    local text_tag = "<" .. table.concat(rgb, ",") .. ">"
    local shade_tag = "<" .. table.concat(shade, ",") .. ">"

    return shade_tag .. "(" .. text_tag .. caller .. shade_tag .. ":" ..
        text_tag .. line .. shade_tag .. ")<r> " .. text
  end

  local function expected_default(caller, line, text)
    return expected(caller, line, COLOURS.beige, BEIGE_SHADE, text)
  end

  -- The line this is called from.
  local function here()
    return debug.getinfo(2, "l").currentline
  end

  local function named_caller(text, opts)
    local line = here() + 1
    g.debug(text, opts)

    return line
  end

  local function print_caller(text, opts)
    local line = here() + 1
    g.debug.print(text, opts)

    return line
  end

  local function log(text)
    g.debug(text, { skip = 1 })
  end

  local function wrapped_caller(text)
    local line = here() + 1
    log(text)

    return line
  end

  local function tail_caller(text)
    return log(text)
  end

  setup(function()
    g = Glu("Glu")
  end)

  before_each(function()
    output = {}
    real_decho = _G.decho
    _G.decho = function(text) output[#output + 1] = text end

    for name, rgb in pairs(COLOURS) do
      real_colours[name] = color_table[name]
      color_table[name] = { rgb[1], rgb[2], rgb[3] }
    end
  end)

  after_each(function()
    _G.decho = real_decho

    for name in pairs(COLOURS) do
      color_table[name] = real_colours[name]
      real_colours[name] = nil
    end
  end)

  -- ========================================================================
  -- caller and line
  -- ========================================================================

  describe("caller", function()
    it("should report a named caller and its line", function()
      local line = named_caller("hello")

      assert.are.same({ expected_default("named_caller", line, "hello\n") }, output)
    end)

    it("should report the name the caller was called by", function()
      local alias = named_caller
      local line = alias("hello")

      assert.are.same({ expected_default("alias", line, "hello\n") }, output)
    end)

    it("should report the same caller through print", function()
      local line = print_caller("hello")

      assert.are.same({ expected_default("print_caller", line, "hello\n") }, output)
    end)

    it("should report a wrapper's caller with skip 1", function()
      local line = wrapped_caller("hello")

      assert.are.same({ expected_default("wrapped_caller", line, "hello\n") }, output)
    end)

    it("should keep the line of an anonymous caller", function()
      local line

      ;(function()
        line = here() + 1
        g.debug("hello")
      end)()

      assert.are.same({ expected_default("unknown", line, "hello\n") }, output)
    end)

    it("should report unknown for a skip beyond the stack", function()
      g.debug("hello", { skip = 1000 })

      assert.are.same({ expected_default("unknown", "???", "hello\n") }, output)
    end)

    it("should report unknown for a skip beyond the runtime's range", function()
      g.debug("hello", { skip = 2 ^ 32 })
      g.debug("hello", { skip = 2 ^ 40 })
      g.debug("hello", { skip = 1e300 })

      local line = expected_default("unknown", "???", "hello\n")
      assert.are.same({ line, line, line }, output)
    end)

    it("should report unknown for a frame lost to a tail call", function()
      tail_caller("hello")

      assert.are.same({ expected_default("unknown", "???", "hello\n") }, output)
    end)
  end)

  -- ========================================================================
  -- options
  -- ========================================================================

  describe("options", function()
    it("should default to beige and skip 0 for an empty table", function()
      local line = named_caller("hello", {})

      assert.are.same({ expected_default("named_caller", line, "hello\n") }, output)
    end)

    it("should accept a colour name alone", function()
      local line = named_caller("hello", { colour = "__glu_debug_dark" })

      assert.are.same({
        expected("named_caller", line, { 20, 30, 40 }, { 105, 115, 125 }, "hello\n")
      }, output)
    end)

    it("should accept an RGB table alone", function()
      local line = named_caller("hello", { colour = { 80, 140, 200 } })

      assert.are.same({
        expected("named_caller", line, { 80, 140, 200 }, { 0, 55, 115 }, "hello\n")
      }, output)
    end)

    it("should accept skip alone", function()
      local line = wrapped_caller("hello")

      assert.are.same({ expected_default("wrapped_caller", line, "hello\n") }, output)
    end)

    it("should accept skip 0", function()
      local line = named_caller("hello", { skip = 0 })

      assert.are.same({ expected_default("named_caller", line, "hello\n") }, output)
    end)

    it("should leave the caller's tables unchanged", function()
      local rgb = { 80, 140, 200 }
      local opts = { colour = rgb, skip = 0 }

      named_caller("hello", opts)

      assert.are.same({ 80, 140, 200 }, rgb)
      assert.are.equal(rgb, opts.colour)
      assert.are.equal(0, opts.skip)
      assert.are.same(COLOURS.beige, color_table.beige)
    end)
  end)

  -- ========================================================================
  -- punctuation shade (the original helper's adjust_colour, by 85)
  -- ========================================================================

  describe("punctuation shade", function()
    local cases = {
      { "darken a light colour", { 250, 240, 230 }, { 165, 155, 145 } },
      { "lighten a dark colour", { 20, 30, 40 }, { 105, 115, 125 } },
      { "stop darkening at 0", { 255, 255, 10 }, { 170, 170, 0 } },
      { "stop lightening at 255", { 250, 0, 0 }, { 255, 85, 85 } },
      { "lighten black", { 0, 0, 0 }, { 85, 85, 85 } },
      { "darken white", { 255, 255, 255 }, { 170, 170, 170 } },
    }

    for _, case in ipairs(cases) do
      local label, rgb, shade = case[1], case[2], case[3]

      it("should " .. label, function()
        local line = named_caller("hello", { colour = rgb })

        assert.are.same({ expected("named_caller", line, rgb, shade, "hello\n") }, output)
      end)
    end

    it("should shade a named colour the same way", function()
      local line = named_caller("hello", { colour = "__glu_debug_light" })

      assert.are.same({
        expected("named_caller", line, { 250, 240, 230 }, { 165, 155, 145 }, "hello\n")
      }, output)
    end)
  end)

  -- ========================================================================
  -- message
  -- ========================================================================

  describe("message", function()
    it("should reset once, between the prefix and the message", function()
      named_caller("hello")

      local _, resets = output[1]:gsub("<r>", "")
      assert.are.equal(1, resets)
      assert.is_truthy(output[1]:find(")<r> hello\n", 1, true))
    end)

    it("should add a newline when there is none", function()
      named_caller("hello")

      assert.are.equal("hello\n", output[1]:sub(-6))
    end)

    it("should keep an existing newline as it is", function()
      named_caller("hello\n")

      assert.are.equal(" hello\n", output[1]:sub(-7))
    end)

    it("should only look at the end for a newline", function()
      named_caller("hello\nworld")

      assert.are.equal(" hello\nworld\n", output[1]:sub(-13))
    end)

    it("should echo a bare newline for an empty message", function()
      local line = named_caller("")

      assert.are.same({ expected_default("named_caller", line, "\n") }, output)
    end)

    it("should leave the message's own colour tags alone", function()
      named_caller("<255,0,0>hello<r>")

      assert.is_truthy(output[1]:find(")<r> <255,0,0>hello<r>\n", 1, true))
    end)
  end)

  -- ========================================================================
  -- invalid input
  -- ========================================================================

  describe("invalid input", function()
    local nan = 0 / 0

    local function rejects(label, ...)
      local args = { n = select("#", ...), ... }

      it("should reject " .. label, function()
        assert.has_error(function()
          g.debug(unpack(args, 1, args.n))
        end)
        assert.has_error(function()
          g.debug.print(unpack(args, 1, args.n))
        end)
        assert.are.same({}, output)
      end)
    end

    rejects("missing text")
    rejects("nil text", nil, {})
    rejects("number text", 42)
    rejects("false text", false)
    rejects("table text", {})

    rejects("false opts", "hello", false)
    rejects("string opts", "hello", "maroon")
    rejects("number opts", "hello", 1)

    rejects("false skip", "hello", { skip = false })
    rejects("string skip", "hello", { skip = "1" })
    rejects("negative skip", "hello", { skip = -1 })
    rejects("fractional skip", "hello", { skip = 1.5 })
    rejects("NaN skip", "hello", { skip = nan })
    rejects("infinite skip", "hello", { skip = math.huge })

    rejects("false colour", "hello", { colour = false })
    rejects("number colour", "hello", { colour = 42 })
    rejects("unknown colour name", "hello", { colour = "__glu_debug_no_such_colour" })
    rejects("empty colour name", "hello", { colour = "" })
    rejects("two channels", "hello", { colour = { 1, 2 } })
    rejects("four channels", "hello", { colour = { 1, 2, 3, 4 } })
    rejects("a channel above 255", "hello", { colour = { 256, 0, 0 } })
    rejects("a channel below 0", "hello", { colour = { 0, -1, 0 } })
    rejects("a fractional channel", "hello", { colour = { 0, 0, 1.5 } })
    rejects("a NaN channel", "hello", { colour = { nan, 0, 0 } })
    rejects("a string channel", "hello", { colour = { "1", 2, 3 } })

    it("should reject a bad skip even when the colour is good", function()
      assert.has_error(function()
        g.debug("hello", { colour = "beige", skip = -1 })
      end)
      assert.are.same({}, output)
    end)

    it("should reject a bad colour even when the skip is good", function()
      assert.has_error(function()
        g.debug("hello", { colour = "__glu_debug_no_such_colour", skip = 1 })
      end)
      assert.are.same({}, output)
    end)
  end)

  -- ========================================================================
  -- set_defaults
  -- ========================================================================

  describe("set_defaults", function()
    -- A fresh instance each time, so held defaults never reach another spec.
    local glu

    local function defaults_caller(text, opts)
      local line = here() + 1
      glu.debug(text, opts)

      return line
    end

    local function defaults_log(text)
      glu.debug(text, { skip = 1 })
    end

    local function defaults_wrapped_caller(text)
      local line = here() + 1
      defaults_log(text)

      return line
    end

    before_each(function()
      glu = Glu("Glu")
    end)

    after_each(function()
      deleteNamedEventHandler("glu", glu.handler_name)
    end)

    it("should use a default colour name when a call gives none", function()
      glu.debug.set_defaults({ colour = "__glu_debug_dark" })

      local line = defaults_caller("hello")

      assert.are.same({
        expected("defaults_caller", line, { 20, 30, 40 }, { 105, 115, 125 }, "hello\n")
      }, output)
    end)

    it("should use a default RGB table when a call gives none", function()
      glu.debug.set_defaults({ colour = { 250, 240, 230 } })

      local line = defaults_caller("hello", {})

      assert.are.same({
        expected("defaults_caller", line, { 250, 240, 230 }, { 165, 155, 145 }, "hello\n")
      }, output)
    end)

    it("should use the default through print", function()
      glu.debug.set_defaults({ colour = "__glu_debug_dark" })

      local line = here() + 1
      glu.debug.print("hello")

      assert.is_truthy(output[1]:find(":<20,30,40>" .. line .. "<", 1, true))
    end)

    it("should let a call's colour win over the default", function()
      glu.debug.set_defaults({ colour = "__glu_debug_dark" })

      local line = defaults_caller("hello", { colour = "__glu_debug_light" })

      assert.are.same({
        expected("defaults_caller", line, { 250, 240, 230 }, { 165, 155, 145 }, "hello\n")
      }, output)
    end)

    it("should keep the default when a call gives only skip", function()
      glu.debug.set_defaults({ colour = "__glu_debug_dark" })

      local line = defaults_wrapped_caller("hello")

      assert.are.same({
        expected("defaults_wrapped_caller", line, { 20, 30, 40 }, { 105, 115, 125 }, "hello\n")
      }, output)
    end)

    it("should hold the defaults across calls", function()
      glu.debug.set_defaults({ colour = "__glu_debug_dark" })

      local first = defaults_caller("one")
      local second = defaults_caller("two")

      assert.are.same({
        expected("defaults_caller", first, { 20, 30, 40 }, { 105, 115, 125 }, "one\n"),
        expected("defaults_caller", second, { 20, 30, 40 }, { 105, 115, 125 }, "two\n"),
      }, output)
    end)

    it("should restore the built-in colour for an empty table", function()
      glu.debug.set_defaults({ colour = "__glu_debug_dark" })
      glu.debug.set_defaults({})

      local line = defaults_caller("hello")

      assert.are.same({ expected_default("defaults_caller", line, "hello\n") }, output)
    end)

    it("should keep its own copy of an RGB table", function()
      local rgb = { 20, 30, 40 }
      local opts = { colour = rgb }

      glu.debug.set_defaults(opts)

      assert.are.same({ 20, 30, 40 }, rgb)
      assert.are.equal(rgb, opts.colour)

      rgb[1] = 250
      opts.colour = "__glu_debug_light"

      local line = defaults_caller("hello")

      assert.are.same({
        expected("defaults_caller", line, { 20, 30, 40 }, { 105, 115, 125 }, "hello\n")
      }, output)
    end)

    it("should hold defaults for its own instance only", function()
      glu.debug.set_defaults({ colour = "__glu_debug_dark" })

      local line = named_caller("hello")

      assert.are.same({ expected_default("named_caller", line, "hello\n") }, output)
    end)

    local nan = 0 / 0

    local function rejects(label, ...)
      local args = { n = select("#", ...), ... }

      it("should reject " .. label .. " and keep what it held", function()
        glu.debug.set_defaults({ colour = "__glu_debug_dark" })

        assert.has_error(function()
          glu.debug.set_defaults(unpack(args, 1, args.n))
        end)

        local line = defaults_caller("hello")

        assert.are.same({
          expected("defaults_caller", line, { 20, 30, 40 }, { 105, 115, 125 }, "hello\n")
        }, output)
      end)
    end

    rejects("missing defaults")
    rejects("false defaults", false)
    rejects("string defaults", "maroon")

    rejects("a default skip", { skip = 1 })
    rejects("a default skip beside a colour", { colour = "__glu_debug_light", skip = 1 })
    rejects("an unknown default", { color = "__glu_debug_light" })

    rejects("false colour", { colour = false })
    rejects("number colour", { colour = 42 })
    rejects("unknown colour name", { colour = "__glu_debug_no_such_colour" })
    rejects("two channels", { colour = { 1, 2 } })
    rejects("four channels", { colour = { 1, 2, 3, 4 } })
    rejects("a channel above 255", { colour = { 256, 0, 0 } })
    rejects("a channel below 0", { colour = { 0, -1, 0 } })
    rejects("a fractional channel", { colour = { 0, 0, 1.5 } })
    rejects("a NaN channel", { colour = { nan, 0, 0 } })
  end)
end)
