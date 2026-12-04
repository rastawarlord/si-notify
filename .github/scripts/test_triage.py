"""Tests for triage.py. Run: python3 -m unittest discover -s .github/scripts"""

import unittest

import triage

BODY = "### Area\n\niPhone app\n\n### What happened?\n\nThe list was empty."


class TriageTest(unittest.TestCase):
    def test_a_new_report_is_labelled_and_thanked(self):
        labels, comment = triage.plan("opened", "[Bug] Empty list", BODY)
        self.assertEqual(labels, ["area: app"])
        self.assertIn("Thank you", comment)

    def test_an_edit_with_nothing_private_stays_quiet(self):
        self.assertEqual(triage.plan("edited", "x", BODY), (["area: app"], None))

    def test_unknown_area_gets_no_area_label(self):
        self.assertEqual(triage.plan("edited", "x", "### Area\n\nNot sure"), ([], None))
        self.assertEqual(triage.plan("edited", "x", None), ([], None))

    def test_private_things_are_flagged_without_repeating_them(self):
        secret = "abc123def456ghi"
        body = "address https://some-random-words.trycloudflare.com and pairing code: " + secret
        labels, comment = triage.plan("opened", "help", body)
        self.assertIn("private-info", labels)
        self.assertIn("a tunnel address and a pairing code", comment)
        self.assertNotIn(secret, comment)
        self.assertNotIn("some-random-words", comment)

    def test_the_bilingual_form_and_chinese_reports(self):
        body = "### Area / 范围\n\nServer / 服务器\n\n### What happened? / 发生了什么？\n\n列表是空的。配对码页面看起来很奇怪。"
        labels, comment = triage.plan("opened", "[Bug] 列表为空", body)
        self.assertEqual(labels, ["area: server"])
        self.assertIn("感谢反馈", comment)
        labels, comment = triage.plan("opened", "帮助", "配对码：zhongwen-123456")
        self.assertIn("private-info", labels)
        self.assertNotIn("zhongwen", comment)
        self.assertIn("警告", comment)

    def test_ordinary_words_are_not_flagged(self):
        self.assertEqual(triage.private_things("The pairing code screen and the token field look odd."), [])


if __name__ == "__main__":
    unittest.main()
