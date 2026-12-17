"""
Artha Adapter
-------------
Connects Mitra with ARTHA (Enterprise Accounts, Finance & FP&A CFO Cockpit).
Protocol: REST API.
"""
from __future__ import annotations

import os
import time
import httpx

from app.ecosystem.base_adapter import (
    AdapterCapability,
    BaseBHIVAdapter,
    IntegrationManifest,
    IntegrationProtocol,
    IntegrationRequest,
    IntegrationResponse,
)


class ArthaAdapter(BaseBHIVAdapter):

    @property
    def product_name(self) -> str:
        return "ARTHA"

    def _create_manifest(self) -> IntegrationManifest:
        base_url = (
            os.getenv("ARTHA_API_BASE")
            or os.getenv("ARTHA_API_URL")
            or "https://artha.blackholeinfiverse.com"
        ).rstrip("/")
        return IntegrationManifest(
            product_name=self.product_name,
            protocol=IntegrationProtocol.REST,
            base_url=base_url,
            capabilities=[
                AdapterCapability.QUERY,
                AdapterCapability.EXECUTE,
                AdapterCapability.NOTIFY,
            ],
            auth_type="bearer_or_api_key",
            timeout_seconds=15,
            retry_count=2,
            rate_limit_per_minute=120,
            event_topics=[
                "fpa.cfo_cockpit.queried",
                "fpa.signal.triggered",
                "fpa.decision_brief.created",
                "mitra.cfo.interaction",
            ],
        )

    def _build_headers(self, request: IntegrationRequest) -> dict:
        token = (os.getenv("ARTHA_SERVICE_TOKEN") or os.getenv("ARTHA_API_KEY") or "").strip()
        headers = {
            "X-Trace-ID": request.trace_id,
            "X-Source": "mitra",
            "Content-Type": "application/json",
        }
        if request.user_id:
            headers["X-User-ID"] = str(request.user_id)
        if token:
            headers["Authorization"] = f"Bearer {token}"
            headers["X-API-Key"] = token
        return headers

    async def query(self, request: IntegrationRequest) -> IntegrationResponse:
        start = time.time()
        try:
            base_url = self._manifest.base_url
            headers = self._build_headers(request)
            action_path = str(request.action or "api/v1/fpa/cfo-cockpit").lstrip("/")
            async with httpx.AsyncClient(timeout=self._manifest.timeout_seconds) as client:
                resp = await client.get(
                    f"{base_url}/{action_path}",
                    params=request.payload or {},
                    headers=headers,
                )
                latency = (time.time() - start) * 1000
                if resp.status_code < 400:
                    self._record_success(latency)
                    return IntegrationResponse(
                        success=True,
                        data=resp.json(),
                        trace_id=request.trace_id,
                        source_product=self.product_name,
                        latency_ms=latency,
                    )
                error = f"HTTP {resp.status_code}: {resp.text[:200]}"
                self._record_error(error)
                return IntegrationResponse(
                    success=False,
                    error=error,
                    trace_id=request.trace_id,
                    source_product=self.product_name,
                    latency_ms=latency,
                )
        except Exception as exc:
            latency = (time.time() - start) * 1000
            self._record_error(str(exc))
            return IntegrationResponse(
                success=False,
                error=str(exc),
                trace_id=request.trace_id,
                source_product=self.product_name,
                latency_ms=latency,
            )

    async def execute(self, request: IntegrationRequest) -> IntegrationResponse:
        start = time.time()
        try:
            base_url = self._manifest.base_url
            headers = self._build_headers(request)
            action_path = str(request.action or "api/v1/mitra/chat").lstrip("/")
            async with httpx.AsyncClient(timeout=self._manifest.timeout_seconds) as client:
                resp = await client.post(
                    f"{base_url}/{action_path}",
                    json=request.payload or {},
                    headers=headers,
                )
                latency = (time.time() - start) * 1000
                if resp.status_code < 400:
                    self._record_success(latency)
                    return IntegrationResponse(
                        success=True,
                        data=resp.json(),
                        trace_id=request.trace_id,
                        source_product=self.product_name,
                        latency_ms=latency,
                    )
                error = f"HTTP {resp.status_code}: {resp.text[:200]}"
                self._record_error(error)
                return IntegrationResponse(
                    success=False,
                    error=error,
                    trace_id=request.trace_id,
                    source_product=self.product_name,
                    latency_ms=latency,
                )
        except Exception as exc:
            latency = (time.time() - start) * 1000
            self._record_error(str(exc))
            return IntegrationResponse(
                success=False,
                error=str(exc),
                trace_id=request.trace_id,
                source_product=self.product_name,
                latency_ms=latency,
            )
