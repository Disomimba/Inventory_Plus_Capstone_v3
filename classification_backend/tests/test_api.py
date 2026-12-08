import unittest

import httpx
from fastapi.testclient import TestClient

from app.api import create_app
from app.classification import HardwareProductClassifier


class ClassificationApiTests(unittest.TestCase):
    def _client(self, role: str) -> TestClient:
        def restore_session(request: httpx.Request) -> httpx.Response:
            self.assertEqual(request.url.path, "/rest/v1/rpc/profile_restore_session_v1")
            self.assertEqual(request.headers["apikey"], "publishable-test-key")
            return httpx.Response(
                200,
                json={"profile": {"id": "user-1", "location_id": "store-1", "role": role}},
            )

        auth_client = httpx.Client(transport=httpx.MockTransport(restore_session))
        app = create_app(
            classifier=HardwareProductClassifier.load_default(semantic_mode="disabled"),
            auth_client=auth_client,
            supabase_url="https://example.supabase.co",
            supabase_publishable_key="publishable-test-key",
        )
        return TestClient(app)

    def test_requires_session_and_admin_role(self) -> None:
        client = self._client("cashier")
        payload = {"product_name": "Claw Hammer", "engine": "existing"}
        self.assertEqual(client.post("/v1/classification", json=payload).status_code, 401)
        response = client.post(
            "/v1/classification",
            json=payload,
            headers={"Authorization": "Bearer cashier-session"},
        )
        self.assertEqual(response.status_code, 403)

    def test_admin_receives_existing_classification_contract(self) -> None:
        client = self._client("admin")
        response = client.post(
            "/v1/classification",
            json={"product_name": "Claw Hammer", "engine": "existing"},
            headers={"Authorization": "Bearer admin-session"},
        )
        self.assertEqual(response.status_code, 200)
        result = response.json()
        self.assertEqual(result["schema_version"], "classification-v3")
        self.assertTrue(result["read_only"])
        self.assertIn("identified_product_type", result["result"])


if __name__ == "__main__":
    unittest.main()
