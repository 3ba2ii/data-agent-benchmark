"""Azure OpenAI client creation and cached Azure AD credentials."""
from __future__ import annotations

import asyncio
import json
import time

from azure.identity.aio import DefaultAzureCredential
from openai import AsyncAzureOpenAI

from ..config import BenchSettings


class TokenProvider:
    """Azure AD token for Azure OpenAI, cached until shortly before expiry. Tries DefaultAzureCredential first and
    falls back to Azure PowerShell (Get-AzAccessToken), whose module load can exceed the SDK's subprocess timeout."""

    SCOPE = "https://cognitiveservices.azure.com/.default"
    _PWSH = ("$t = Get-AzAccessToken -ResourceUrl 'https://cognitiveservices.azure.com' -ErrorAction Stop; "
             "$tok = if ($t.Token -is [securestring]) { [System.Net.NetworkCredential]::new('', $t.Token).Password } else { $t.Token }; "
             "@{ token = $tok; expires = $t.ExpiresOn.ToUnixTimeSeconds() } | ConvertTo-Json -Compress")

    def __init__(self, settings: BenchSettings) -> None:
        self._credential = DefaultAzureCredential(
            exclude_interactive_browser_credential=True, exclude_powershell_credential=True,
            **({"tenant_id": settings.llm.tenant_id} if settings.llm.tenant_id else {}))
        self._token: str | None = None
        self._expires = 0.0
        self._lock = asyncio.Lock()

    async def __call__(self) -> str:
        async with self._lock:
            if self._token and time.time() < self._expires - 300:
                return self._token
            try:
                t = await self._credential.get_token(self.SCOPE)
                self._token, self._expires = t.token, float(t.expires_on)
            except Exception:
                proc = await asyncio.create_subprocess_exec(
                    "pwsh", "-NoProfile", "-NonInteractive", "-Command", self._PWSH,
                    stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
                out, err = await asyncio.wait_for(proc.communicate(), timeout=180)
                if proc.returncode != 0:
                    raise RuntimeError(f"Could not get an Azure token (DefaultAzureCredential and Azure PowerShell failed): {err.decode()[:300]}")
                data = json.loads(out.decode())
                self._token, self._expires = data["token"], float(data["expires"])
            return self._token

    async def close(self) -> None:
        await self._credential.close()


def create_client(settings: BenchSettings, *, token_provider: TokenProvider | None = None) -> AsyncAzureOpenAI:
    if not settings.llm.endpoint:
        raise RuntimeError("DBBENCH_LLM_ENDPOINT is not set (see .env.example).")
    return AsyncAzureOpenAI(
        azure_endpoint=settings.llm.endpoint,
        api_version=settings.llm.api_version,
        azure_ad_token_provider=token_provider if token_provider is not None else TokenProvider(settings),
        timeout=settings.llm.network_timeout_seconds,
        max_retries=4,
    )
