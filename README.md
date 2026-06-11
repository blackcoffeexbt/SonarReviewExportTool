# Sonar Output Formatter

Export unresolved SonarQube issues for one project and format them as JSONL, JSON, and Markdown.

The project is intentionally small: [`export-sonar-issues.sh`](export-sonar-issues.sh) is the only script.

## Requirements

- Bash
- `curl`
- `jq`
- A SonarQube user token with permission to browse the target project

## Configuration

Copy the example environment file and fill in your local values:

```sh
cp .env.example .env
```

Then load it before running the exporter:

```sh
source .env
```

The script reads these environment variables:

| Variable | Required | Default | Description |
| --- | --- | --- | --- |
| `SONAR_TOKEN` | Yes | none | SonarQube token used for API authentication. |
| `SONAR_HOST` | No | `http://localhost:9000` | Base URL for the SonarQube server. |
| `SONAR_PROJECT` | No | `lnbitsbox` | SonarQube project key to export issues from. |
| `SONAR_BRANCH` | No | empty | Optional branch name. Leave empty for the main project view. |

## Usage

```sh
./export-sonar-issues.sh <security|reliability|maintainability> <blocker|high|medium|med|low|info>
```

Examples:

```sh
./export-sonar-issues.sh reliability medium
./export-sonar-issues.sh security high
./export-sonar-issues.sh maintainability low
```

The `med` severity is accepted as an alias for `medium`.

## Output

For each run, the script writes files using this pattern:

```text
sonar-<type>-<level>.jsonl
sonar-<type>-<level>.json
sonar-<type>-<level>.md
```

For example:

```text
sonar-reliability-medium.jsonl
sonar-reliability-medium.json
sonar-reliability-medium.md
```

The Markdown file is intended for quick review. The JSONL and JSON files preserve the issue data returned by the SonarQube API.

## Notes

- Only unresolved issues are exported.
- The script uses the SonarQube issues API with Clean Code impact fields: `impactSoftwareQualities` and `impactSeverities`.
- Generated `sonar-*` report files are ignored by `.gitignore`.
- `.env` is ignored so local tokens do not get committed.

## Troubleshooting

If the script exits with `Set SONAR_TOKEN first`, load your environment file or export the token manually:

```sh
export SONAR_TOKEN="your_token_here"
```

If SonarQube returns an API error, the script prints the JSON error response before exiting. Check the host URL, project key, token permissions, and optional branch name.
