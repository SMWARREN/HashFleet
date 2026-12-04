# Automation

HashFleet has two workflows. Neither approves or merges pull requests, and neither
updates `main` directly. The release workflow can create a separate Homebrew update
branch and pull request.

## CI (`.github/workflows/ci.yml`, workflow `HashFleet CI`)

Runs on pull requests and on pushes to `main`, with a read-only token and no secrets. It never uses `pull_request_target`. Branch protection should require exactly one check: **`CI required`**. Contributors do not need any secret to get a result.

It runs repository syntax and contract checks, website tests and build, Swift package tests, the CLI build, unsigned macOS and iOS simulator builds on the standard arm64 `xcode-27` preview runner with Xcode 27.2, and SonarQube analysis in Docker via `swift-sonar-kit` on `ubuntu-24.04`. Preview runner availability is not guaranteed. Heavy simulator UI tests are manual: run the workflow with mode `simulator-ui-tests`. `runner-check` only confirms runner access.

### SwiftLint

SwiftLint 0.65.1 is a separate required CI job using the existing `.swiftlint.yml`.
The upstream portable archive is SHA-256 pinned and version-checked before use.
It runs `swiftlint lint --strict --no-cache`, without automatic corrections or a
suppression baseline. Reproduce locally with that same version and command.
Strict mode fails on warnings as well as errors. The configured `unused_import`
analyzer rule requires a compiler log and is **not** executed by this lint job.
Adding CI does not imply existing lint violations have been repaired.

### Offline contracts and Sonar review

`Scripts/ci/repo-checks.sh` also runs PHP backend, APNs response parsing, bundle
allowlist, browser-tool interface, pure capture-helper, and Sonar source/test
classification contracts. PHP 8.3+ with `pdo_sqlite` is
required. The Node contracts use `*.node-test.mjs` and `node --test`, separately
from the website's Vitest suites. They verify payload framing and bounded helper
bindings, not a real browser journey. No miner, APNs delivery, or production
deployment is exercised by these checks. The required website job runs the same
Vitest suite with V8 coverage, builds the website, then runs the real CLI installer
contracts against newly created temporary homes only. Coverage reports stay in
the runner's temporary directory. A failed PHP, website, or installer command
fails its job and therefore `CI required`; these commands are not advisory.

For a local website coverage run, use `npm run test:coverage` from `website`,
passing `-- --coverage.reportsDirectory=<private-output-directory>` to keep
generated reports outside the checkout. Build with `npm run build` before running
`Server/tests/deployment_test.py` from the repository root. Set
`HASHFLEET_TEST_PHP` to your PHP executable and `JCODE_SCRATCH_DIR` to an owned
scratch directory. The installer tests never target an existing hosting home.

A source-only Sonar scan does not collect coverage or execute app tests. A
successful scanner upload or passing SwiftLint job is not proof that the Sonar
quality gate passed. Inspect the server's actual gate conditions and unresolved
issues. Sonar is not yet a hosted required check in this workflow, so a green
GitHub run does not currently certify its quality gate.

On November 9, 2026, the local coverage-backed analysis passed the unchanged
quality gate with 80.3% new-code coverage, zero unresolved issues, and zero
hotspots. Actual V8, Node, Python, and PHPDBG reports were imported. The final
checks included 239 website tests, 145 backend checks, and 10 isolated installer
tests. Twelve findings were individually reviewed as false positives with
source-bound explanations, not blanket-suppressed. Those local dispositions
do not automatically transfer to a new Sonar server. Offline handler tests do
not certify browser accessibility or React scheduling; PHPDBG coverage does
not establish coverage of uncalled closures or the CLI-only installer body.

Some findings need contextual review rather than automatic rewrites: Playwright
payloads must remain single function expressions, their helpers must stay inside
that expression, cURL callback parameters are positional, and configuration
`require` calls must retain their array return values. The offline VM tests
evaluate fixed repository fixtures only, but that boundary still needs explicit
security review. Accessibility and contrast findings also need contextual
evidence. Do not blanket-suppress these rules, invent coverage, or lower the gate
to obtain a passing result. Publishing the reusable scanner toolkit and adding
its hosted gate remain separate integration work. The local reusable wrapper
0.5.0 now validates JavaScript/TypeScript LCOV and PHP source inventory alongside
its existing report formats. Its 468-test suite passed with three existing skips;
actual LCOV and PHP reports validated unchanged, and the installed package passed
its example workflow. This is local validation, not a published toolkit release
or an end-to-end hosted scan. Hosted integration still needs an approved
reachable Sonar server, a pinned published toolkit, and commit-bound report and
gate checks. Missing reports or a failed gate must fail `CI required`. Do not
label the hosted gate complete merely because the local analysis passed.


### Hosted Sonar options researched November 9, 2026

The operator authorized publication of the separate wrapper repository and
hosting research, not a paid subscription, public exposure of the local server,
or a HashFleet merge. The local passing gate is not hosted acceptance.

- **Preferred candidate: SonarQube Cloud OSS plan.** Official documentation
  describes free analysis of public repositories, unlimited branch and pull
  request analysis, and custom gates. Cloud supports Swift, PHP, Python and
  JavaScript/TypeScript, including native LCOV import. Confirm OSS eligibility
  during account onboarding and select CI-based analysis for real coverage.
  This avoids operating a public server or exposing the development Mac.
- **Compatibility work is still required.** The current wrapper checks for an
  exact `sonarapple` plugin in `server.py`; it is not a Cloud-compatible client
  merely because LCOV validation now works. A separately tested backend adapter
  must preserve validation and gate enforcement, use Cloud-supported analyzers
  and issue formats, and validate an actual scan before becoming required CI.
  Local profiles, baseline and reviewed dispositions do not migrate implicitly.
- **Self-hosted alternative:** a dedicated HTTPS Sonar server can retain the
  existing plugin-based workflow, but adds hosting, upgrades, backups, access
  control and plugin compatibility obligations. Community Build does not supply
  the same native PR-analysis capabilities as commercial Server editions.
  No infrastructure or subscription has been purchased.
- **Fork safety:** untrusted PR builds must not receive `SONAR_TOKEN`. A trusted
  scan stage needs exact repository/commit binding and an explicit fork policy.
  A scanner upload alone cannot pass the gate: wait for the actual result and
  make failures, missing reports and missing mandatory results fail CI.

Primary references checked on the date above:

- [Cloud subscription plans](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/subscription-plans)
- [OSS signup](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/signing-up-for-plan)
- [Cloud Swift support](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/languages/swift)
- [Cloud languages](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/languages)
- [Cloud coverage import](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/test-coverage/javascript-typescript-test-coverage)
- [GitHub integration and gate/fork behavior](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/ci-based-analysis/github-actions-for-sonarcloud)
- [Server editions](https://www.sonarsource.com/plans-and-pricing/sonarqube/)

## Release (`.github/workflows/release.yml`, workflow `HashFleet Release`)

Starts only after a successful `HashFleet CI` run. It is never triggered by a pull request.

1. **Trust gate.** The `workflow_run` must be a completed, successful push to `main` of this repository from `.github/workflows/ci.yml`, and the release workflow itself must run from `main`. A manual run needs a CI run ID and must also be started on `main`. `Scripts/release/release.py plan` re-checks the run through the API and decides whether the version in `version.txt` still needs a release.
2. **Protected environment.** The release job uses the `release` environment, restricted to `main`. Store signing and notarization secrets there, not in repository secrets. The workflow fails by name if any is missing. An optional required reviewer adds a separate approval before signing, beyond the reviewed version PR.
3. **Exact commit.** The job checks out the planned SHA and confirms it is reachable from `main`. `prepare.sh` compiles unsigned packages in a step without signing secrets. Only afterwards does `build.sh` import the temporary signing key and sign/notarize the separate packages into `$RUNNER_TEMP/hashfleet-release`.
4. **Publish.** `release.py publish` uploads only checksum-verified packages and opens a Homebrew pull request. Signing secrets are given only to the missing-secret preflight and signing step, never to compilation. These steps share a runner, so reviewed `main` code remains the trust boundary. The default token is given to the publish step only.

The direct-download Mac build preserves bundle ID `app.hashfleet.mac` for existing
installations. `prepare.sh` sets and verifies that ID before preparing the separate
CLI. App Store builds retain the `app.hashfleet` project default.

Releases run one at a time (`release-global`) and are never cancelled midway. A pending run may be replaced by a newer one, which is safe because planning is recomputed from `main`.

### Manual steps and limits

- To release a new version, change `version.txt` in a reviewed pull request and merge it. Nothing is tagged or published for an unchanged version.
- A human reviews and merges the Homebrew pull request. GitHub may require **Approve workflows to run** for PRs created by the default token. The repository setting "Allow GitHub Actions to create and approve pull requests" permits creation, but these workflows never submit approving reviews or merge.
- Published releases must be treated as immutable. Do not replace the assets of an old version. Fix forward with a new version.
- Never put signing material in a pull request, an issue, or a log.

### App Store launch version alignment, November 16, 2026

The public iPhone/iPad App Store listing reports version `1.0`. The matching
direct Mac app and separate CLI release uses `1.0.0` in `version.txt`, because
the release pipeline requires a three-part stable version. This is release-number
alignment, not a claim that the different platform binaries are identical.
`prepare.sh` passes this version to the Mac app's `MARKETING_VERSION` and uses it
in the separate CLI archive name. The new artifacts must be built from the
reviewed commit after its required push-to-main CI checks pass, then signed,
notarized and verified before publication. The published `v0.1.0` tag and assets
remain unchanged. This release does not upload or resubmit the iOS app.

### One-time signing setup

An authorized maintainer must add these secrets to the `release` environment:

| Secret | Value |
| --- | --- |
| `MACOS_CERTIFICATE_P12` | Standard Base64-encoded Developer ID Application certificate and private key; ASCII line wrapping is accepted |
| `MACOS_CERTIFICATE_PASSWORD` | Password protecting that exported P12 |
| `APPLE_SIGNING_IDENTITY` | Developer ID Application identity name or certificate SHA-1 |
| `APPLE_TEAM_ID` | Team ID expected in both signatures |
| `APPLE_API_KEY_P8` | App Store Connect notarization API private key text |
| `APPLE_API_KEY_ID` | Notarization key ID |
| `APPLE_API_ISSUER_ID` | Notarization issuer ID |

The certificate decoder removes only ASCII whitespace used for Base64 wrapping,
then validates the standard alphabet and padding strictly. Empty input, other
formatting and non-ASCII characters still fail without exposing the input in
errors. This does not bypass PKCS#12 import, signing identity checks, signature
verification, notarization or Gatekeeper assessment. No secret value is changed.

### Add the credentials, step by step

These credentials sign the separate **Developer ID Mac app and CLI downloads**,
not an iOS App Store submission. Keep private material outside the repository.

1. Open **HashFleet → Settings → Environments → release** on GitHub. Under
   **Environment secrets**, use **Add environment secret** for each name above.
   Keep the deployment branch rule restricted to `main`.
2. On your Mac, open **Keychain Access → My Certificates**. Find the valid
   **Developer ID Application** identity used for your existing downloads and
   expand it to confirm its private key is present. Export the certificate and
   private-key pair as a password-protected **.p12**, outside this checkout.
   A .cer alone is insufficient. Do not select Apple Development or Apple
   Distribution. If the private key is missing, use its original Mac/keychain
   rather than creating a replacement blindly.
3. Convert that P12 to Base64 locally and paste into **MACOS_CERTIFICATE_P12**:

   ```sh
   base64 -i "$HOME/private-signing/HashFleet-DeveloperID.p12" | pbcopy
   ```

   Adjust the private path. Set **MACOS_CERTIFICATE_PASSWORD** to the export
   password. Base64 is not encryption. Clear your clipboard after pasting and
   keep the P12 protected. Never paste these values into chat, issues, or source.
4. Set **APPLE_SIGNING_IDENTITY** to the matching full certificate identity name
   (for example, `Developer ID Application: Your Name (TEAMID)`) or certificate
   SHA-1. Set **APPLE_TEAM_ID** to its Apple Developer Team ID.
   `security find-identity -v -p codesigning` lists names and fingerprints without
   exporting private keys. Do not post its output publicly unnecessarily.
5. In **App Store Connect → Users and Access → Integrations → App Store Connect API**,
   use an authorized **team API key** supporting notarization. This workflow
   expects a team key and issuer ID, not an individual key. Reuse a suitable key
   whose private file is securely retained. A new key requires appropriate account
   permissions and secure retention of its private-key download.
6. Add the complete **.p8 text**, including BEGIN/END lines and newlines, as
   **APPLE_API_KEY_P8** (raw text, not Base64). Add its key ID as
   **APPLE_API_KEY_ID** and issuer UUID as **APPLE_API_ISSUER_ID**.
7. Confirm all **seven names** are listed in the release environment. GitHub does
   not reveal stored values later. You do not need to share them with an agent.
   Merge the reviewed automation PR when its checks pass. A later reviewed
   `version.txt` bump triggers the first real signing/notarization run. That run,
   not merely adding secrets, verifies the pipeline. Never overwrite old releases.

Primary references: GitHub's **Installing an Apple certificate on macOS runners for
Xcode development**, Apple's **Creating API Keys for App Store Connect API**, and
**TN3147: Migrating to the latest notarization tool**. This guide does not export
or upload credentials.

No credentials are shipped with the repository. Do not export or upload an owner's
keys without their approval. The new signed pipeline is not end-to-end verified until
a real version passes signing, notarization and publication with these credentials.
Missing credentials never cause an unsigned fallback.

If publication stops after creating a tag or draft, inspect the retained draft and
Actions logs. The workflow deliberately refuses to overwrite it. If publication
succeeded but only the Homebrew PR failed, an authorized maintainer can retry just
`python3 Scripts/release/release.py homebrew --version X.Y.Z` from a trusted checkout
with `gh` authenticated. Existing matching PRs are reused, not automatically merged.

The website is tested and built by CI, not automatically deployed to the private host.
Its deployed versioned download links need updating when a new release is published.

### Website publication verified November 9, 2026

At 09:58 UTC, the operator-authorized frontend-only publication deployed the build
from `828c9b1`. All 239 website tests and the production build passed beforehand.
Only three hashed JS/CSS assets and `index.html` changed, with a private original-index
backup, assets promoted before the entry point, and old assets retained for rollback.
Before/after fingerprints confirmed that backend code, API, configuration, database,
permissions, Apache policy, and crontab were unchanged. The existing host policy was
deliberately preserved rather than overwritten with the repository's different policy.

The unchanged public HTTP audit checked 47 responses. All tested build bytes and
security headers matched. Its strict result remains **failed** for the previously
documented `/.git/config` status difference: actual 403 versus expected 404. The path
remains denied. No assertion was relaxed, and this is not a browser, accessibility,
or comprehensive production-security certification. Deployment does not merge the PR
or activate the release pipeline.

Code-fix agents may follow `.github/copilot-instructions.md` and open PRs when explicitly
enabled and assigned by a maintainer. These files do not activate a paid agent service.
