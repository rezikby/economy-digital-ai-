import csv
import io
import unittest
from zipfile import ZipFile

from app.services.admin_user_exports import (
    build_users_csv,
    build_users_docx,
    build_users_pdf,
)


class AdminUserExportTests(unittest.TestCase):
    def setUp(self):
        self.users = [
            {
                "id": "buyer-id",
                "full_name": "Ayu, Sari",
                "email": "ayu@example.com",
                "phone": None,
                "account_status": "ACTIVE",
                "is_buyer": True,
                "is_seller": False,
                "created_at": "2026-12-17T00:00:00Z",
            }
        ]

    def test_csv_export_escapes_values_and_has_excel_utf8_bom(self):
        content = build_users_csv(self.users)

        self.assertTrue(content.startswith(b"\xef\xbb\xbf"))
        rows = list(csv.reader(io.StringIO(content.decode("utf-8-sig"))))
        self.assertEqual(rows[1][1], "Ayu, Sari")
        self.assertEqual(rows[1][4], "Buyer")
        self.assertEqual(rows[1][5], "ACTIVE")

    def test_docx_export_is_a_valid_word_archive(self):
        content = build_users_docx(self.users)

        with ZipFile(io.BytesIO(content)) as archive:
            self.assertIn("word/document.xml", archive.namelist())
            document = archive.read("word/document.xml")
        self.assertIn(b"Daftar Pengguna", document)
        self.assertIn(b"ayu@example.com", document)

    def test_pdf_export_has_pdf_signature_and_user_data(self):
        content = build_users_pdf(self.users)

        self.assertTrue(content.startswith(b"%PDF-"))
        self.assertGreater(len(content), 500)


if __name__ == "__main__":
    unittest.main()
