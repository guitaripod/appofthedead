#!/usr/bin/env python3
"""Check App of the Dead's translated lesson content against the English source.

Usage: check_content_l10n.py LANG [NAME ...]

LANG is an app localization (de, es, fr, it, ja, ko, pt-BR, zh-Hans, zh-Hant, da, fi, nb, pl, sv, is). Each translated
file is Resources/content-l10n/LANG/NAME.LANG.json, where NAME is a belief system id, `achievements` or
`path_previews`; with no NAME every file is checked. A file passes when it has the English file's exact shape, keeps
every id, number, icon, color, type and criterion, answers each question with the translated option at the English
option's position (true or false unchanged, matching answers equal to the flattened pairs), translates every sentence
(no more than a tenth of the strings of four words or more left identical to the English) and keeps the Markdown
emphasis count of each lesson. Prints one line per file and exits 1 when any fails or is missing.
"""

import json
import os
import re
import sys
import unicodedata

APP = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RESOURCES = os.path.join(APP, "Resources")
SYSTEMS = sorted(name[:-5] for name in os.listdir(os.path.join(RESOURCES, "belief_systems")) if name.endswith(".json"))
NAMES = SYSTEMS + ["achievements", "path_previews"]
FIXED = {"id", "icon", "color", "type", "order", "xpReward", "totalXP", "requiredScore", "criteria", "total_lessons", "unlock_count"}
LANGUAGES = {"de", "es", "fr", "it", "ja", "ko", "pt-BR", "zh-Hans", "zh-Hant", "da", "fi", "nb", "pl", "sv", "is"}
SCRIPTS = ("CYRILLIC", "GREEK", "CJK", "HIRAGANA", "KATAKANA", "HANGUL", "ARABIC", "HEBREW", "DEVANAGARI", "THAI", "GURMUKHI")
OWN_SCRIPTS = {"ja": {"CJK", "HIRAGANA", "KATAKANA"}, "ko": {"HANGUL", "CJK"}, "zh-Hans": {"CJK"}, "zh-Hant": {"CJK"}}


def source_path(name):
    folder = RESOURCES if name in ("achievements", "path_previews") else os.path.join(RESOURCES, "belief_systems")
    return os.path.join(folder, f"{name}.json")


def target_path(language, name):
    return os.path.join(RESOURCES, "content-l10n", language, f"{name}.{language}.json")


def compare(english, translated, path, problems, strings):
    """Walks both trees together, collecting shape errors and the (english, translated) string pairs."""
    if type(english) is not type(translated):
        problems.append(f"{path}: {type(english).__name__} became {type(translated).__name__}")
        return
    if isinstance(english, dict):
        if set(english) != set(translated):
            problems.append(f"{path}: keys {sorted(set(english) ^ set(translated))} differ")
            return
        for key in english:
            if key in FIXED:
                if english[key] != translated[key]:
                    problems.append(f"{path}.{key}: must stay {english[key]!r}")
            else:
                compare(english[key], translated[key], f"{path}.{key}", problems, strings)
    elif isinstance(english, list):
        if len(english) != len(translated):
            problems.append(f"{path}: {len(english)} items became {len(translated)}")
            return
        for index, (a, b) in enumerate(zip(english, translated)):
            compare(a, b, f"{path}[{index}]", problems, strings)
    elif isinstance(english, str):
        if not translated.strip():
            problems.append(f"{path}: empty")
        strings.append((english, translated, path))
    elif english != translated:
        problems.append(f"{path}: must stay {english!r}")


def questions(system):
    for lesson in system.get("lessons", []):
        yield from lesson["questions"]
    yield from system.get("masteryTest", {}).get("questions", [])


def check_answers(english, translated, problems):
    for source, target in zip(questions(english), questions(translated)):
        where = source["id"]
        if source["type"] == "trueFalse":
            if target["correctAnswer"] != source["correctAnswer"]:
                problems.append(f"{where}: true/false answer must stay {source['correctAnswer']!r}")
        elif source["type"] == "multipleChoice":
            position = source["options"].index(source["correctAnswer"])
            if target["options"][position] != target["correctAnswer"]:
                problems.append(f"{where}: correctAnswer must equal options[{position}] exactly")
            if len(set(target["options"])) != len(target["options"]):
                problems.append(f"{where}: two options are identical")
        elif source["type"] == "matching":
            flat = [side for pair in target["pairs"] for side in (pair["left"], pair["right"])]
            if target["correctAnswer"] != flat:
                problems.append(f"{where}: correctAnswer must be the translated pairs flattened in order")


def check_emphasis(english, translated, problems):
    for source, target in zip(english.get("lessons", []), translated.get("lessons", [])):
        if source["content"].count("*") != target["content"].count("*"):
            problems.append(f"{source['id']}: content has {target['content'].count('*')} asterisks, English has {source['content'].count('*')}")


def script_of(character):
    """The writing system a letter belongs to when it is not Latin, from its Unicode name."""
    name = unicodedata.name(character, "")
    return next((script for script in SCRIPTS if name.startswith(script)), None)


def stray_scripts(language, strings):
    """Letters of a script the language does not write and the English string did not already contain."""
    allowed = OWN_SCRIPTS.get(language, set())
    found = []
    for english, translated, path in strings:
        for character in set(translated) - set(english):
            script = script_of(character)
            if script and script not in allowed:
                found.append(f"{path}: stray {script.lower()} {character!r}")
    return found


def check(language, name):
    path = target_path(language, name)
    if not os.path.exists(path):
        return ["missing"]
    try:
        translated = json.load(open(path, encoding="utf-8"))
    except json.JSONDecodeError as error:
        return [f"invalid JSON: {error}"]
    english = json.load(open(source_path(name), encoding="utf-8"))
    problems, strings = [], []
    compare(english, translated, name, problems, strings)
    if problems:
        return problems
    problems.extend(stray_scripts(language, strings))
    if name in SYSTEMS:
        check_answers(english, translated, problems)
        check_emphasis(english, translated, problems)
    sentences = [(a, b) for a, b, _ in strings if len(re.findall(r"\w+", a)) >= 4]
    same = [a for a, b in sentences if a.strip() == b.strip()]
    if sentences and len(same) > len(sentences) / 10:
        problems.append(f"{len(same)} of {len(sentences)} sentences left in English, e.g. {same[0][:60]!r}")
    return problems


def main():
    if len(sys.argv) < 2 or sys.argv[1] not in LANGUAGES:
        sys.exit(__doc__)
    language, names = sys.argv[1], sys.argv[2:] or NAMES
    failed = 0
    for name in names:
        problems = check(language, name)
        if problems:
            failed += 1
            print(f"FAIL {language} {name}: " + "; ".join(problems[:5]) + (f" (+{len(problems) - 5} more)" if len(problems) > 5 else ""))
        else:
            print(f"ok   {language} {name}")
    print(f"{language}: {len(names) - failed} of {len(names)} files pass")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
