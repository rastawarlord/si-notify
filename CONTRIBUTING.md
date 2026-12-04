# Asking for features, reporting bugs and contributing
# 功能建议、问题反馈与参与开发

中文用户：在应用中使用**设置 > 反馈**，或在 **Issues** 页面新建问题，可以直接用中文填写。请不要写入配对码、通知令牌或服务器地址。

## Users
In the app: **Settings > Feedback**, then **Report a bug** or **Request a feature**. Or open the
repository's **Issues** tab and choose **New issue**. Anyone with a free GitHub account can do this, and
what you write is public. Never include your pairing code, notify token or server address.

What happens next: GitHub Actions labels the request by area, replies to say it arrived, and warns you
if something private seems to be in it.

## Developers
1. Open or pick an issue.
2. Branch from `main`.
3. Make the change with tests. Regenerate the Xcode project after adding files:
   `python3 scripts/gen_pbxproj.py "$PWD"`
4. Run every test: `python3 scripts/test.py` (the server repository must sit next to this one).
5. New or changed text needs Chinese: edit `scripts/strings.py`, run it, then run it with `--audit`.
6. Update `CHANGELOG.md`, both READMEs and `docs/test-cases.md`.
7. Open a pull request. The checks run by themselves.

## The pipeline, and its cost
| When | What runs | Where |
|------|-----------|-------|
| Pull request | Lint and checks, unit tests, release build, security scan | Linux and macOS |
| Push to `main`, or **Run workflow** | The same, plus the screen tests | Linux and macOS |
| Tag `v*` | Everything, then a GitHub Release | Linux and macOS |
| Mondays | Security scan; Dependabot looks for newer actions | Linux and macOS |
| Issue opened or edited | Labels, reply, private information warning | Linux |

Before pushing, the quick checks can be run on your computer: `ruff check .`, `actionlint`,
`python3 -m unittest discover -s .github/scripts` and `python3 scripts/strings.py --check`.
Stages are described in the [README](README.md#the-pipeline).

It runs on GitHub Actions with open source linters and CodeQL. The repository is public, and GitHub's standard runners are free for
public repositories. See <https://docs.github.com/en/billing/concepts/product-billing/github-actions>.

Contributions are accepted under the [MIT license](LICENSE).
