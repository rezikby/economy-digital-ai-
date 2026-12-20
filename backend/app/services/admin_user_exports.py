import csv
from datetime import datetime
from html import escape
from io import BytesIO, StringIO
from typing import Any

from docx import Document
from docx.enum.section import WD_ORIENT
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.shared import Pt
from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER
from reportlab.lib.pagesizes import A4, landscape
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import mm
from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle


_HEADERS = (
    "ID",
    "Nama",
    "Email",
    "Telepon",
    "Tipe akun",
    "Status",
    "Bergabung",
)


def _account_type(user: dict[str, Any]) -> str:
    roles = []
    if user.get("is_buyer"):
        roles.append("Buyer")
    if user.get("is_seller"):
        roles.append("Seller")
    return ", ".join(roles)


def _format_created_at(value: Any) -> str:
    if not isinstance(value, str) or not value:
        return ""
    try:
        date = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return value
    return date.astimezone().strftime("%d/%m/%Y %H:%M")


def _rows(users: list[dict[str, Any]]) -> list[list[str]]:
    return [
        [
            str(user.get("id") or ""),
            str(user.get("full_name") or ""),
            str(user.get("email") or ""),
            str(user.get("phone") or ""),
            _account_type(user),
            str(user.get("account_status") or ""),
            _format_created_at(user.get("created_at")),
        ]
        for user in users
    ]


def build_users_csv(users: list[dict[str, Any]]) -> bytes:
    output = StringIO(newline="")
    writer = csv.writer(output)
    writer.writerow(_HEADERS)
    writer.writerows(_rows(users))
    return ("\ufeff" + output.getvalue()).encode("utf-8")


def build_users_docx(users: list[dict[str, Any]]) -> bytes:
    document = Document()
    section = document.sections[0]
    section.orientation = WD_ORIENT.LANDSCAPE
    section.page_width, section.page_height = (
        section.page_height,
        section.page_width,
    )
    document.add_heading("Daftar Pengguna", level=1)
    document.add_paragraph(f"Total akun: {len(users)}")
    document.styles["Normal"].font.size = Pt(9)
    table = document.add_table(rows=1, cols=len(_HEADERS))
    table.style = "Table Grid"
    table.alignment = WD_TABLE_ALIGNMENT.CENTER
    for cell, label in zip(table.rows[0].cells, _HEADERS):
        cell.text = label
    for values in _rows(users):
        for cell, value in zip(table.add_row().cells, values):
            cell.text = value
    output = BytesIO()
    document.save(output)
    return output.getvalue()


def build_users_pdf(users: list[dict[str, Any]]) -> bytes:
    output = BytesIO()
    document = SimpleDocTemplate(
        output,
        pagesize=landscape(A4),
        rightMargin=12 * mm,
        leftMargin=12 * mm,
        topMargin=12 * mm,
        bottomMargin=12 * mm,
    )
    base_styles = getSampleStyleSheet()
    heading = ParagraphStyle(
        "ExportHeading",
        parent=base_styles["Heading1"],
        textColor=colors.HexColor("#003399"),
    )
    cell_style = ParagraphStyle(
        "ExportCell",
        parent=base_styles["BodyText"],
        fontName="Helvetica",
        fontSize=7,
        leading=9,
    )
    header_style = ParagraphStyle(
        "ExportHeader",
        parent=cell_style,
        fontName="Helvetica-Bold",
        textColor=colors.white,
        alignment=TA_CENTER,
    )
    data = [[Paragraph(escape(label), header_style) for label in _HEADERS]]
    data.extend(
        [
            Paragraph(escape(value), cell_style)
            for value in row
        ]
        for row in _rows(users)
    )
    table = Table(
        data,
        colWidths=[45 * mm, 34 * mm, 47 * mm, 28 * mm, 25 * mm, 23 * mm, 32 * mm],
        repeatRows=1,
        hAlign="LEFT",
    )
    table.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#003399")),
                ("GRID", (0, 0), (-1, -1), 0.3, colors.HexColor("#D9E1F2")),
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
                ("LEFTPADDING", (0, 0), (-1, -1), 4),
                ("RIGHTPADDING", (0, 0), (-1, -1), 4),
                ("TOPPADDING", (0, 0), (-1, -1), 5),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 5),
                (
                    "ROWBACKGROUNDS",
                    (0, 1),
                    (-1, -1),
                    [colors.white, colors.HexColor("#F2F6FF")],
                ),
            ]
        )
    )
    document.build(
        [
            Paragraph("Daftar Pengguna", heading),
            Paragraph(f"Total akun: {len(users)}", cell_style),
            Spacer(1, 8),
            table,
        ]
    )
    return output.getvalue()
