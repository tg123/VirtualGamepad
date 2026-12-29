std = "lua51"

unused_args = false
max_line_length = false

-- Undefined globals are wowlua-ls's job, it knows the WoW API. It checks the
-- packaged addon (.github/workflows/bigwig.yml), so not tests.
-- Writes stay checked here: wowlua-ls doesn't report overwriting Blizzard's
-- globals, which causes taint.
ignore = { "113" }

exclude_files = {
    ".release/**",
    "wow-ui-source/**",
}

globals = {
    "SLASH_VIRTUALGAMEPAD1",
    "SLASH_VIRTUALGAMEPAD2",
    "SlashCmdList",
    "VirtualGamepad",
    "VirtualGamepadDB",
}

-- The test installs fake WoW globals.
files["tests/**/*.lua"] = { ignore = { "1.." } }
