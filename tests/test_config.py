"""Sensitive configuration stays outside the tracked settings."""
from __future__ import annotations

import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from src.agent.client import create_client
from src.config import load_settings


class SensitiveSettingsTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        config = self.root / "config"
        config.mkdir()
        raw = {
            "Llm": {"Endpoint": "https://legacy.example.invalid", "TenantId": "legacy-tenant"},
            "Agent": {}, "Servers": [], "DataSources": [],
        }
        (config / "benchsettings.json").write_text(json.dumps(raw), encoding="utf-8")

    def test_loads_sensitive_values_from_dotenv(self):
        (self.root / ".env").write_text(
            "DBBENCH_LLM_ENDPOINT=https://local.example.invalid\n"
            "DBBENCH_LLM_TENANT_ID=local-tenant\n"
            "DBBENCH_PG_PASSWORD=local-admin\n"
            "DBBENCH_READER_PASSWORD=local-reader\n",
            encoding="utf-8",
        )
        with patch.dict(os.environ, {"DBBENCH_ROOT": str(self.root)}, clear=True):
            settings = load_settings()
            self.assertEqual(settings.llm.endpoint, "https://local.example.invalid")
            self.assertEqual(settings.llm.tenant_id, "local-tenant")
            self.assertEqual(settings.admin_password, "local-admin")
            self.assertEqual(settings.reader_password, "local-reader")

    def test_process_environment_overrides_dotenv(self):
        (self.root / ".env").write_text(
            "DBBENCH_LLM_ENDPOINT=https://local.example.invalid\n"
            "DBBENCH_LLM_TENANT_ID=local-tenant\n", encoding="utf-8",
        )
        env = {
            "DBBENCH_ROOT": str(self.root),
            "DBBENCH_LLM_ENDPOINT": "https://process.example.invalid",
            "DBBENCH_LLM_TENANT_ID": "",
        }
        with patch.dict(os.environ, env, clear=True):
            settings = load_settings()
            self.assertEqual(settings.llm.endpoint, "https://process.example.invalid")
            self.assertIsNone(settings.llm.tenant_id)

    def test_missing_environment_ignores_json_and_only_blocks_model_calls(self):
        with patch.dict(os.environ, {"DBBENCH_ROOT": str(self.root)}, clear=True):
            settings = load_settings()
            self.assertEqual(settings.llm.endpoint, "")
            self.assertIsNone(settings.llm.tenant_id)
            with self.assertRaisesRegex(RuntimeError, "DBBENCH_LLM_ENDPOINT is not set"):
                create_client(settings)


if __name__ == "__main__":
    unittest.main()
