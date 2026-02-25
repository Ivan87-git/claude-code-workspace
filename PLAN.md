# Implementation Plan: Tableau Testing Validation CLI

## Context
Building a Python CLI tool from scratch that validates Azure DevOps work items for Tableau testing quality. The project has no source code yet — only CLAUDE.md, .gitignore, and git scaffolding exist.

**Key decisions:**
- Mock/fixture data first; real Azure DevOps API added in a later phase
- Console report output only (no FastAPI server yet)
- Rule-based quality checks (no LLM calls)
- CLI tool only: `python src/main.py --task-id <ID>`

---

## Phase 1 — Foundation

Build the data contracts and shared infrastructure everything else depends on.

**Files to create:**
- `requirements.txt` — pinned dependencies (see below)
- `.env.example` — env var template
- `src/models.py` — Pydantic v2 models (`WorkItem`, `FeatureType`, `ValidationIssue`, `Severity`, `ValidationResult`, `ValidationReport`)
- `src/validators/__init__.py` — `BaseValidator` ABC + `ALL_VALIDATORS` registry
- `src/rule_loader.py` — YAML loading utility (`load_rules() -> tuple[dict, dict]`)
- `src/rules/default_rules.yaml` — all thresholds, keywords, rule IDs, severities
- `src/rules/tableau_templates.yaml` — feature-type keywords and templates
- `tests/conftest.py` — shared pytest fixtures
- `tests/fixtures/work_items/TASK-001.json` through `TASK-008.json`
- `tests/fixtures/projects/sample_project.json`

**Key design decisions:**

### models.py
```python
class FeatureType(Enum):
    CHART, FILTER, DRILL_DOWN, DASHBOARD, CALCULATED_FIELD, DATA_SOURCE, LOD, UNKNOWN

class WorkItem(BaseModel):
    id: str
    title: str
    description: str          # raw HTML from AzDO
    acceptance_criteria: str  # raw HTML from AzDO
    feature_type: FeatureType
    tags: list[str]
    state: str
    work_item_type: str
    raw_fields: dict[str, Any]

    # Computed properties (strip HTML using html.parser)
    @property
    def description_text(self) -> str: ...
    @property
    def acceptance_criteria_text(self) -> str: ...

    @classmethod
    def from_azure_fields(cls, id: str, fields: dict) -> "WorkItem":
        """Maps AzDO field names to model attrs; detects feature_type from tags+title."""
```

Feature type detection lives in `from_azure_fields()` using `tableau_templates.yaml`'s `feature_type_keywords` section. Returns `FeatureType.UNKNOWN` (never raises) — `CompletenessValidator` flags UNKNOWN as ERROR.

```python
class ValidationIssue(BaseModel):
    rule_id: str        # e.g. "COMP-001"
    severity: Severity  # ERROR | WARNING | INFO
    validator: str
    field: str | None
    message: str
    suggestion: str | None

class ValidationResult(BaseModel):
    work_item_id: str
    work_item_title: str
    issues: list[ValidationIssue]
    passed: bool           # True if no ERRORs
    validated_at: datetime

    @property
    def error_count(self) -> int: ...
    @property
    def warning_count(self) -> int: ...
```

### validators/__init__.py
```python
class BaseValidator(abc.ABC):
    validator_name: str = ""

    def __init__(self, rules: dict[str, Any]) -> None:
        self.rules = rules.get(self.validator_name, {})
        self.logger = logging.getLogger(f"tableau_validator.{self.validator_name}")

    @abc.abstractmethod
    def validate(self, work_item: WorkItem) -> list[ValidationIssue]: ...

    # Shared utilities: _strip_html, _keyword_present, _word_count, _make_issue
```

`_make_issue` reads severity from `self.rules` so YAML can override severity without code changes.

`ALL_VALIDATORS` list at bottom of `__init__.py` — `main.py` imports and iterates it. Adding a new validator = create file + add to list.

### default_rules.yaml structure
Top-level keys match `validator_name`. Validators scope via `rules.get(self.validator_name, {})`.

Sections: `completeness`, `description_quality`, `acceptance_criteria`, `test_coverage`, `data_validation`, `tableau_specifics`.

Each rule entry has: `rule_id`, `severity`, `message`, `suggestion` (and keyword lists/thresholds).

Rule ID namespacing: `COMP-*`, `QUAL-*`, `AC-*`, `TC-*`, `DVAL-*`, `TSPEC-*`.

### Fixture format
Mirrors the AzDO REST API `fields` dict to make real-API switchover seamless:
```json
{
  "id": "TASK-001",
  "fields": {
    "System.Title": "...",
    "System.Description": "<p>...</p>",
    "Microsoft.VSTS.Common.AcceptanceCriteria": "<ul>...</ul>",
    "System.Tags": "chart; filter",
    "System.State": "Active",
    "System.WorkItemType": "Task"
  }
}
```
Eight fixtures: TASK-001 (all good), TASK-002 through TASK-008 each targeting a specific failure condition per validator.

---

## Phase 2 — Mock Client + CLI Skeleton

Wire up a running end-to-end path before any real validators exist.

**Files to create:**
- `src/azure_integration.py` — `AzureClientBase` ABC, `MockAzureClient`, `AzureClient` stub
- `src/main.py` — argparse + orchestration loop
- `src/reporter.py` — console report formatter

### azure_integration.py
```python
class AzureClientBase(abc.ABC):
    @abc.abstractmethod
    def get_work_item(self, task_id: str) -> WorkItem: ...
    @abc.abstractmethod
    def get_project_work_items(self, project_name: str) -> list[WorkItem]: ...

class MockAzureClient(AzureClientBase):
    """Reads tests/fixtures/work_items/{task_id}.json → WorkItem"""

class AzureClient(AzureClientBase):
    """Real azure-devops-python-api client (Phase 4)"""
```

### main.py CLI args
```
python src/main.py --task-id TASK-001
python src/main.py --project MyProject
python src/main.py --task-id TASK-001 --mock
python src/main.py --task-id TASK-001 --no-color
python src/main.py --task-id TASK-001 --verbose   # show INFO issues too
python src/main.py --task-id TASK-001 --rules-dir PATH
```

`--mock` defaults to `True` when `AZURE_DEVOPS_PAT` env var is not set.

**Exit codes:** 0 = all passed, 1 = any failed (enables CI pipeline use).

### reporter.py console format
```
=============================================================
  TABLEAU TESTING VALIDATION REPORT
  Task: TASK-001 — "Validate Revenue Chart Filter Behavior"
  Validated: 2026-02-25 14:32:01
=============================================================

  STATUS: FAILED  (3 errors, 2 warnings)

  ERRORS
  ------
  [COMP-002] completeness > acceptance_criteria
    Acceptance criteria field is empty.
    Fix: Add specific criteria in the format "When X, then Y."

  WARNINGS
  --------
  [QUAL-002] description_quality > description
    Description word count is 34 (minimum: 50).
    Fix: Expand with numbered test steps.

=============================================================
  Result: 1 of 1 tasks FAILED
=============================================================
```

Issues ordered: ERRORs → WARNINGs → INFO. Within each group: sorted by `rule_id` (deterministic for tests).
ANSI colors gated on `sys.stdout.isatty()` or `--no-color`. Use `colorama` for Windows compatibility.
Line width from `shutil.get_terminal_size()`, fallback 65.

---

## Phase 3 — Validators (tests-first, one at a time)

Build in this order (broadest → most specific):

### 1. `src/validators/completeness.py` — `CompletenessValidator`
Check required fields are non-empty: title, description, acceptance_criteria, feature_type (not UNKNOWN), data source keyword in description.

### 2. `src/validators/description_quality.py` — `DescriptionQualityValidator`
- Min word count (configurable, default 50)
- No placeholder text (TBD, TODO, Lorem, N/A)
- Step indicators present (numbered list, bullets, or `<ol>` HTML tags — check both raw HTML and stripped text)

### 3. `src/validators/acceptance_criteria.py` — `AcceptanceCriteriaValidator`
Checks AC field only:
- Min word count
- "When X, then Y" pattern (regex)
- No vague phrases ("works correctly", "as expected", etc.)
- At least one quantified result (dollar amount, %, date, count)

### 4. `src/validators/test_coverage.py` — `TestCoverageValidator`
- Normal behavior keywords present
- Edge case keywords present
- Error condition keywords present (INFO level)
- Feature-type-specific rules from YAML: filter tasks → filter type keywords; dashboard tasks → cross-filter keywords

### 5. `src/validators/data_validation.py` — `DataValidationValidator`
- Specific data values/ranges (regex patterns for numbers, dates, quarters)
- Source system comparison language ("matches source", "verify against SQL", etc.)

### 6. `src/validators/tableau_specifics.py` — `TableauSpecificsValidator`
- Tableau terminology present (worksheet, dashboard, LOD, context filter, etc.)
- Cross-filter check for multi-sheet dashboards
- Performance check: only fires when large-dataset keywords present but performance keywords absent

### Test pattern for each validator
```python
def test_passes_with_good_item(good_work_item, default_rules):
    assert XValidator(default_rules).validate(good_work_item) == []

def test_detects_specific_failure(target_fixture, default_rules):
    issues = XValidator(default_rules).validate(target_fixture)
    assert "RULE-ID" in [i.rule_id for i in issues]

def test_issue_has_actionable_suggestion(target_fixture, default_rules):
    issues = XValidator(default_rules).validate(target_fixture)
    issue = next(i for i in issues if i.rule_id == "RULE-ID")
    assert issue.suggestion and len(issue.suggestion) > 10
```

---

## Phase 4 — Real Azure DevOps Integration

- Implement `AzureClient` using `azure-devops-python-api`
- Add retry on HTTP 429 with `tenacity` (exponential backoff)
- Raise `AuthenticationError` on 401/403 with helpful `.env` setup message
- Integration test: run against real project, compare output to mock equivalents

---

## Phase 5 — Polish

- `docs/` — usage guide, example reports, rule configuration guide
- `pytest --cov=src` coverage report
- `black src/ tests/` + `flake8 src/ tests/` clean pass
- Optionally: `--output json` flag on reporter

---

## requirements.txt
```
# Core
pydantic>=2.5,<3.0
pyyaml>=6.0
python-dotenv>=1.0

# Azure DevOps
azure-devops>=7.1
msrest>=0.7

# Retry logic
tenacity>=8.2

# CLI output
colorama>=0.4.6

# Dev / testing
pytest>=7.4
pytest-cov>=4.1
black>=23.0
flake8>=6.0
```

Note: FastAPI, APScheduler, uvicorn intentionally excluded until needed.

---

## Tests directory structure
```
tests/
  conftest.py
  fixtures/
    work_items/  (TASK-001.json … TASK-008.json)
    projects/    (sample_project.json)
  test_models.py
  test_rule_loader.py
  test_validators/
    test_completeness.py
    test_description_quality.py
    test_acceptance_criteria.py
    test_test_coverage.py
    test_data_validation.py
    test_tableau_specifics.py
  test_reporter.py
  test_mock_client.py
  test_integration.py  (end-to-end: fixture → all validators → report)
```

---

## Verification

After Phase 2:
```bash
python src/main.py --task-id TASK-001 --mock   # should print clean report
python src/main.py --task-id TASK-002 --mock   # should show COMP-003 error
```

After Phase 3:
```bash
pytest                  # all tests pass
pytest --cov=src        # coverage report
python src/main.py --project Tableau-QA --mock  # project summary report
```

After Phase 4:
```bash
# With real .env configured:
python src/main.py --task-id <real-id>
python src/main.py --project <real-project>
```
