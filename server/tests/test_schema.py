"""Tests of schema.py: `python3 -m unittest discover -s server`."""

import json
import pathlib
import unittest

import schema
from tests import records

FIXTURES = pathlib.Path(__file__).resolve().parent.parent / "fixtures"


class Accepts(unittest.TestCase):
    def test_a_full_run_record(self):
        schema.validate(records.run())

    def test_a_defect_report(self):
        schema.validate(records.defect())

    def test_a_run_record_with_only_its_required_fields(self):
        record = records.envelope("run")
        record.update({"task": "s", "outcome": "open", "phases": []})
        schema.validate(record)

    def test_optional_envelope_fields_left_out(self):
        record = records.run()
        for key in ("claude_code_version", "model", "effort"):
            del record[key]
        schema.validate(record)

    def test_tokens_error_in_place_of_tokens(self):
        record = records.without(records.run(), "tokens")
        record["tokens_error"] = "transcript_missing"
        schema.validate(record)

    def test_a_phase_without_its_active_seconds(self):
        # They come from the transcript, which may be unreadable, as tokens.
        record = records.run()
        del record["phases"][0]["active_s"]
        schema.validate(record)

    def test_tokens_by_agent_model_and_phase(self):
        # One entry per agent, model and phase: the phase is optional, so
        # that a cost stays computable per model.
        record = records.run()
        record["tokens"][0]["phase"] = "build/l-chunk"
        record["tokens"].append(dict(record["tokens"][0], phase="build/checkpoint"))
        schema.validate(record)

    def test_a_missing_rule_without_its_rule(self):
        schema.validate(records.without(records.defect(category="missing rule"), "rule"))

    def test_the_probe_defect_about_the_patch_tests_rewritten(self):
        schema.validate(records.defect(
            plugin_file="scripts/red-check.sh",
            category="wrong script",
            what="scripts/red-check.sh: a stub's NotImplemented raised inside a <route> reaches "
                 "existing tests as a 500, and the check takes it for a valid red",
            workaround="none",
        ))

    def test_a_word_with_a_slash_that_is_no_path(self):
        schema.validate(records.defect(what="the rule says input/output, the agent did otherwise"))

    def test_a_character_beyond_the_16_bits(self):
        # JSON escapes it as a pair of surrogates, which the parser joins.
        schema.validate(json.loads(json.dumps(records.defect(what="the map \U0001f5fa is empty"))))

    def test_the_spec_s_counted_chunks_and_id(self):
        record = records.run()
        self.assertEqual((record["counted_chunks"], record["spec_id"]), (3, records.SPEC))
        try:
            schema.validate(record)
        except schema.Refused as refused:
            self.fail("refused with %s: %s" % (refused.status, refused.reason))


class Fixtures(unittest.TestCase):
    def test_every_release_s_records_stay_accepted(self):
        files = sorted(FIXTURES.glob("*/*.json"))
        self.assertTrue(files, "no record in server/fixtures/<version>/")
        for path in files:
            with self.subTest(fixture=str(path.relative_to(FIXTURES))):
                record = json.loads(path.read_text(encoding="utf-8"))
                self.assertEqual(record["plugin_version"], path.parent.name)
                schema.validate(record)

    def records_of(self, version):
        return [json.loads(p.read_text(encoding="utf-8"))
                for p in sorted((FIXTURES / version).glob("*.json"))]

    def test_the_0_7_0_records_cover_both_kinds(self):
        self.assertEqual({r["kind"] for r in self.records_of("0.7.0")}, {"run", "defect"})

    def test_the_0_8_0_records_cover_both_kinds_and_the_new_fields(self):
        found = self.records_of("0.8.0")
        self.assertEqual({r["kind"] for r in found}, {"run", "defect"})
        for field in ("counted_chunks", "spec_id"):
            self.assertTrue(any(field in r for r in found), field)
        self.assertTrue(any("check_workflow_files" in r["config_keys"] for r in found))


class RefusesUnknown(unittest.TestCase):
    """What a newer plugin could send: 422, retried by the client."""

    def assert_unknown(self, record):
        with self.assertRaises(schema.Refused) as caught:
            schema.validate(record)
        self.assertEqual(caught.exception.status, 422, caught.exception.reason)

    def test_an_unknown_field_of_the_envelope(self):
        self.assert_unknown(records.run(new_field=1))

    def test_an_unknown_field_inside_a_phase(self):
        record = records.run()
        record["phases"][0]["tokens"] = 3
        self.assert_unknown(record)

    def test_an_unknown_schema(self):
        self.assert_unknown(records.run(schema=2))

    def test_an_unknown_kind(self):
        self.assert_unknown(records.run(kind="metric"))

    def test_an_unknown_task(self):
        self.assert_unknown(records.run(task="review"))

    def test_an_unknown_category(self):
        self.assert_unknown(records.defect(category="slow"))

    def test_unknown_beside_malformed_is_unknown(self):
        self.assert_unknown(records.run(new_field=1, escalations="two"))


class RefusesMalformed(unittest.TestCase):
    """What no plugin sends: 400, never retried."""

    def assert_malformed(self, record):
        with self.assertRaises(schema.Refused) as caught:
            schema.validate(record)
        self.assertEqual(caught.exception.status, 400, caught.exception.reason)

    def test_not_an_object(self):
        self.assert_malformed([records.run()])

    def test_a_missing_required_field(self):
        self.assert_malformed(records.without(records.run(), "phases"))
        self.assert_malformed(records.without(records.defect(), "what"))
        self.assert_malformed(records.without(records.run(), "install_id"))

    def test_a_wrong_type(self):
        self.assert_malformed(records.run(escalations="two"))
        self.assert_malformed(records.run(escalations=True))
        self.assert_malformed(records.run(escalations=-1))
        self.assert_malformed(records.defect(changed_result="yes"))

    def test_a_string_over_its_cap(self):
        self.assert_malformed(records.defect(what="x" * 401))
        self.assert_malformed(records.defect(workaround="x" * 201))
        self.assert_malformed(records.defect(rule="x" * 601))

    def test_a_lone_surrogate_in_a_text(self):
        for field in ("rule", "phase", "agent", "what", "workaround", "os", "model"):
            with self.subTest(field=field):
                self.assert_malformed(records.defect(**{field: "a lone \ud800surrogate"}))
        self.assert_malformed(records.run(config_keys=["test", "\udfff"]))

    def test_a_kind_that_is_not_a_string(self):
        for kind in ([], {}, 1, None):
            with self.subTest(kind=kind):
                self.assert_malformed(records.run(kind=kind))
        self.assert_malformed(records.without(records.run(), "kind"))

    def test_a_list_over_its_cap(self):
        self.assert_malformed(records.run(config_keys=["k"] * 101))

    def test_a_plugin_version_that_is_not_a_version(self):
        self.assert_malformed(records.run(plugin_version="0.7"))
        self.assert_malformed(records.run(plugin_version="latest"))

    def test_an_id_that_is_not_a_uuid(self):
        self.assert_malformed(records.run(record_id="1"))

    def test_tokens_without_their_1h_cache_writes(self):
        # A cache write costs 1.25x the input for 5 minutes, 2x for an hour:
        # cache_write is all of them, cache_write_1h the part at an hour.
        record = records.run()
        del record["tokens"][0]["cache_write_1h"]
        self.assert_malformed(record)

    def test_both_tokens_and_tokens_error(self):
        self.assert_malformed(records.run(tokens_error="transcript_missing"))

    def test_a_bad_counted_chunks(self):
        self.assert_malformed(records.run(counted_chunks=-1))
        self.assert_malformed(records.run(counted_chunks="3"))
        self.assert_malformed(records.run(counted_chunks=3.5))

    def test_a_spec_id_that_is_not_a_lowercase_uuid(self):
        self.assert_malformed(records.run(spec_id="abc"))
        self.assert_malformed(records.run(spec_id=records.SPEC.upper()))


class Filter(unittest.TestCase):
    """The server's filter on a defect's free text."""

    def assert_filtered(self, **fields):
        with self.assertRaises(schema.Refused) as caught:
            schema.validate(records.defect(**fields))
        self.assertEqual(caught.exception.status, 400)
        self.assertEqual(caught.exception.reason, "filter")

    def test_an_email(self):
        self.assert_filtered(what="asked jane.doe@example.com about the rule")

    def test_a_url(self):
        self.assert_filtered(workaround="read https://example.com/notes instead")
        self.assert_filtered(workaround="read www.example.com instead")

    def test_an_absolute_or_home_path(self):
        self.assert_filtered(what="the map named /home/someone/app/src/main.ts")
        self.assert_filtered(what="the token lives in ~/.config/app")
        self.assert_filtered(what="the map named C:\\work\\app.js")

    def test_a_path_outside_the_plugin_folders(self):
        self.assert_filtered(what="src/app/refresh.js: the map gives lines past its end")

    def test_the_probe_defect_about_app_js_as_written(self):
        # x.ext alone is the plugin side's filter: the server does not know each
        # version's files, so it refuses paths, and app.js passes it.
        self.assert_filtered(
            what="code-explorer's map gave refresh() at lines 416-440 of a 200-line "
                 "web/app.js")

    def test_a_plugin_file_outside_the_plugin_folders(self):
        self.assert_filtered(plugin_file="src/app.js")
        self.assert_filtered(plugin_file="/etc/passwd")
        self.assert_filtered(plugin_file="agents/../../secret")


if __name__ == "__main__":
    unittest.main()
