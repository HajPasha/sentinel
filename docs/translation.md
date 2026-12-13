# Translate Sentinel without editing Bash

The [Saffron wizard](saffron.md) also uses a data-only [guide catalog](../locales/guide/fa.json). Copy [the guide starter](../locales/guide/ko.template.json) to `locales/guide/ko.json` alongside the main language file. Keep the English labels as keys. This template adds four examples. Missing guide languages fall back to English.

[Contributing](../CONTRIBUTING.md) · [Persian instructions](persian.md) · [English messages](../locales/en.json) · [Korean starter](../locales/ko.template.json)

## Your first translation

1. Fork Sentinel and create a branch. For Korean, copy `locales/ko.template.json` to `locales/ko.json`. For another language copy `locales/en.json` to a new two-letter lowercase language file. The template includes five Korean examples. A template stays out of the installed language list.
2. Keep the keys on the left. Translate only the values on the right. Keep all numbered placeholders, paths, units, commands and addresses intact. You may reorder placeholders. Leave an English sentence in place until its translation is available. The catalog requires all keys.
3. Save as UTF-8 JSON. Avoid formatting controls, terminal escapes and directional overrides. Use logical character order for right-to-left languages. Keep headings short on a phone. Preserve the meaning of destructive operations, data disclosure and cancellation.
4. If you have a Linux checkout, run `bash scripts/build.sh`, then `bash dist/sentinel.sh --lang ko --setup --dry-run` for Korean. Try a narrow and a wide terminal. Check the same actions in English, especially the default choice when Enter is pressed. Run `bash tests/check.sh` before submitting generated files.
5. You can also submit just the proposed wording through the translation issue form. Include the key, locale, old and new wording and your reasoning. A maintainer can help build and test. Ask a fluent reader to review warnings and translations before publishing.

Example with the address preserved in a placeholder:

```json
{
  "current": "현재 설정: {1}"
}
```

This excerpt illustrates a single edit within the complete file. Do not translate machine IDs or change the approval token `YES`.

## How this works

Reviewed 2026-12-13. The [compiler](../scripts/catalog.py) reads JSON at build time with duplicate-key detection using Python's [JSON decoder](https://docs.python.org/3/library/json.html#json.load). It checks matching keys and numbered fields. It rejects controls and quotes literal strings with [shlex.quote](https://docs.python.org/3/library/shlex.html#shlex.quote). Bash receives literal data and fixed format strings. Catalog text is never evaluated as a command. Keep dynamic fields on single lines. Changing an English sentence requires updating its catalog entry and display test together.

The [renderer](../src/core/dialog.sh) receives display text separately from action IDs. English uses Whiptail. Other built-in locales use the native terminal. Logical UTF-8 order follows the [Unicode bidirectional algorithm](https://www.unicode.org/reports/tr9/). Rendering and glyph widths still depend on the terminal. Unmatched text falls back to the original. CLI reports, unrecognized diagnostics and tool output may appear in English. A catalog check alone cannot certify that every interactive path is translated.

Use `--lang en` or `--lang fa` before an interactive command to change that run. Menu item 13 and `--language` save a selection in the current account’s private `~/.sentinel-language` file. The no-argument menu reads it. Choose English to switch back. A direct CLI action can always specify its locale. Preferences contain no credentials.

The [language tests](../tests/languages.py) check every entry against the compiled output, reject invalid fields and controls, exercise a Korean fixture containing inert shell punctuation, and drive Persian menus in pseudo-terminals. Check real Android and desktop clients separately for bidi, mixed numbers, long values and wide glyphs. Report any untranslated screen with confidential information removed.

## Messages during administrative work

Keys beginning with `worker.` belong to the short message list carried into an administrative task or an SSH or firewall recovery script. The build emits literal per-language functions. The caller passes only the selected vocabulary with quoted positional values. A scheduled rollback keeps the language selected at the start of the trial. Changing the account preference later leaves existing trial files unchanged. Keep authentication commands, port numbers, file paths and the meaning of the timer warnings intact.

The test suite serializes the English and Persian bundles and checks every message in a separate shell. The combined firewall test also checks the language of both generated helpers. Shell command output, raw status fields and programs such as the timezone wizard keep their native format.
