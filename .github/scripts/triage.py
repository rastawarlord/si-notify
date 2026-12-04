#!/usr/bin/env python3
"""Sorts a new bug report or feature request: labels it by area, thanks the sender, and warns if
something private seems to have been pasted in.

Run by .github/workflows/triage.yml. The issue's text arrives in environment variables and is only
ever treated as text: it is never put into a shell command line.

    ISSUE_NUMBER, ISSUE_TITLE, ISSUE_BODY, ISSUE_ACTION   set by the workflow
    --dry-run                                             print what would happen, change nothing
"""

import os
import re
import subprocess
import sys

AREAS = {"iPhone app": "area: app", "Server": "area: server", "Web app": "area: web", "Sender script": "area: sender"}
LABELS = {"bug": "d73a4a", "enhancement": "a2eeef", "needs-triage": "fbca04", "private-info": "b60205",
          "area: app": "0e8a16", "area: server": "1d76db", "area: web": "5319e7", "area: sender": "c5def5"}

# Things that look like they should not be public. Names only are reported, never the text found.
PRIVATE = (
    ("a tunnel address", re.compile(r"https://[a-z0-9-]+\.trycloudflare\.com", re.I)),
    ("a pairing code", re.compile(r"pair(ing)?[ _-]?code\s*[:=]\s*\S{6,}", re.I)),
    ("a token", re.compile(r"(token\s*[:=]\s*\S{12,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_\w{20,})", re.I)),
    ("a pairing code or token", re.compile(r"(配对码|令牌)\s*[:：=]\s*[!-~]{6,}")),
    ("a private key", re.compile(r"BEGIN [A-Z ]*PRIVATE KEY")),
)


def area(body):
    """The label for the Area chosen in the form, or None."""
    found = re.search(r"^### Area(?: / 范围)?\s*\n+\s*(.+?)\s*$", body or "", re.M)
    # The choice reads "Server / 服务器"; the English half decides.
    return AREAS.get(found.group(1).split(" / ")[0]) if found else None


def private_things(text):
    return [name for name, pattern in PRIVATE if pattern.search(text or "")]


def plan(action, title, body):
    """Returns (labels to add, comment to post or None)."""
    labels = [label for label in [area(body)] if label]
    found = private_things("{}\n{}".format(title, body))
    parts = []
    if action == "opened":
        parts.append("Thank you. This has been filed and is waiting to be looked at.\n感谢反馈，已记录，等待处理。")
    if found:
        labels.append("private-info")
        parts.append("**Warning:** this seems to contain {}. Please edit the issue to remove it, and replace "
                     "it: change your pairing code or token, or restart the tunnel for a new address. Editing "
                     "does not erase the earlier version from the edit history.\n\n"
                     "**警告：** 这里似乎包含私密信息（配对码、令牌、密钥或服务器地址）。请编辑删除，并更换它们："
                     "修改配对码或令牌，或重启隧道获取新地址。编辑不会从历史记录中抹去旧版本。".format(" and ".join(found)))
    return labels, "\n\n".join(parts) or None


def gh(*args):
    subprocess.run(["gh"] + list(args), check=True)


def main():
    env = os.environ
    labels, comment = plan(env.get("ISSUE_ACTION", "opened"), env.get("ISSUE_TITLE", ""), env.get("ISSUE_BODY", ""))
    if "--dry-run" in sys.argv:
        print("labels:", labels)
        print("comment:", comment)
        return
    number = str(int(env["ISSUE_NUMBER"]))
    for label in labels:
        # --force creates the label, or leaves an existing one in place.
        gh("label", "create", label, "--color", LABELS[label], "--force")
        gh("issue", "edit", number, "--add-label", label)
    if comment:
        gh("issue", "comment", number, "--body", comment)


if __name__ == "__main__":
    main()
