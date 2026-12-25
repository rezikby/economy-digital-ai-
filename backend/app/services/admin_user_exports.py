import csv
from datetime import datetime, timezone
from html import escape
from io import BytesIO, StringIO
from typing import Any

from docx import Document
from docx.enum.section import WD_ORIENT
from docx.enum.table import WD_CELL_VERTICAL_ALIGNMENT, WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Inches, Pt, RGBColor
from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER
from reportlab.lib.pagesizes import A4, landscape
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import mm
from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle


_HEADERS = (
    "ID",
    "Nama lengkap",
    "Email",
    "Telepon",
    "Tipe akun",
    "Status akun",
    "Bergabung (UTC)",
)
_BRAND_BLUE = "173B70"
_PALE_BLUE = "F1F5FB"
_GRID_BLUE = "D7E0EC"


def _value(value: Any) -> str:
    return "" if value is None else str(value)


def _account_type(user: dict[str, Any]) -> str:
    roles = []
    if user.get("is_buyer"):
        roles.append("Buyer")
    if user.get("is_seller"):
        roles.append("Seller")
    return ", ".join(roles) or "—"


def _format_created_at(value: Any) -> str:
    if not isinstance(value, str) or not value:
        return "—"
    try:
        date = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return value
    if date.tzinfo is None:
        date = date.replace(tzinfo=timezone.utc)
    return date.astimezone(timezone.utc).strftime("%d/%m/%Y %H:%M UTC")


def _exported_at() -> str:
    return datetime.now(timezone.utc).strftime("%d/%m/%Y %H:%M UTC")


def _rows(users: list[dict[str, Any]]) -> list[list[str]]:
    return [
        [
            _value(user.get("id")),
            _value(user.get("full_name")) or "—",
            _value(user.get("email")) or "—",
            _value(user.get("phone")) or "—",
            _account_type(user),
            _value(user.get("account_status")) or "—",
            _format_created_at(user.get("created_at")),
        ]
        for user in users
    ]


def _summary(users: list[dict[str, Any]]) -> tuple[int, int, int, int, int]:
    active_count = sum(
        _value(user.get("account_status")).strip().upper() in {"ACTIVE", "AKTIF"}
        for user in users
    )
    return (
        len(users),
        sum(bool(user.get("is_buyer")) for user in users),
        sum(bool(user.get("is_seller")) for user in users),
        active_count,
        len(users) - active_count,
    )


def _csv_safe(value: str) -> str:
    if value.lstrip(" \t\r\n").startswith(("=", "+", "-", "@")):
        return f"'{value}"
    return value


def build_users_csv(users: list[dict[str, Any]]) -> bytes:
    output = StringIO(newline="")
    writer = csv.writer(output, lineterminator="\r\n")
    writer.writerow(_HEADERS)
    writer.writerows([_csv_safe(value) for value in row] for row in _rows(users))
    return ("\ufeff" + output.getvalue()).encode("utf-8")


def _set_cell_shading(cell: Any, fill: str) -> None:
    properties = cell._tc.get_or_add_tcPr()
    shading = OxmlElement("w:shd")
    shading.set(qn("w:fill"), fill)
    properties.append(shading)


def _set_cell_margins(cell: Any, margin: int = 75) -> None:
    properties = cell._tc.get_or_add_tcPr()
    cell_margins = OxmlElement("w:tcMar")
    for edge in ("top", "start", "bottom", "end"):
        element = OxmlElement(f"w:{edge}")
        element.set(qn("w:w"), str(margin))
        element.set(qn("w:type"), "dxa")
        cell_margins.append(element)
    properties.append(cell_margins)


def _set_table_borders(table: Any) -> None:
    borders = OxmlElement("w:tblBorders")
    for edge in ("top", "left", "bottom", "right", "insideH", "insideV"):
        border = OxmlElement(f"w:{edge}")
        border.set(qn("w:val"), "single")
        border.set(qn("w:sz"), "4")
        border.set(qn("w:color"), _GRID_BLUE)
        borders.append(border)
    table._tbl.tblPr.append(borders)


def _set_repeat_table_header(row: Any) -> None:
    row_properties = row._tr.get_or_add_trPr()
    repeat = OxmlElement("w:tblHeader")
    repeat.set(qn("w:val"), "true")
    row_properties.append(repeat)


def _add_page_field(paragraph: Any, field: str) -> None:
    element = OxmlElement("w:fldSimple")
    element.set(qn("w:instr"), field)
    run = OxmlElement("w:r")
    text = OxmlElement("w:t")
    text.text = "1"
    run.append(text)
    element.append(run)
    paragraph._p.append(element)


def build_users_docx(users: list[dict[str, Any]]) -> bytes:
    document = Document()
    generated_at = _exported_at()
    section = document.sections[0]
    section.orientation = WD_ORIENT.LANDSCAPE
    section.page_width, section.page_height = (
        section.page_height,
        section.page_width,
    )
    section.left_margin = Inches(0.5)
    section.right_margin = Inches(0.5)
    section.top_margin = Inches(0.65)
    section.bottom_margin = Inches(0.65)
    section.header_distance = Inches(0.3)
    section.footer_distance = Inches(0.3)
    document.core_properties.title = "Laporan Daftar Pengguna"
    document.core_properties.subject = "Data akun Buyer dan Seller"
    document.core_properties.author = "Economy Digital"

    normal = document.styles["Normal"]
    normal.font.name = "Calibri"
    normal.font.size = Pt(8)
    normal.font.color.rgb = RGBColor.from_string("263445")
    normal.paragraph_format.space_after = Pt(0)

    header = section.header.paragraphs[0]
    header.alignment = WD_ALIGN_PARAGRAPH.RIGHT
    header_run = header.add_run("ECONOMY DIGITAL  |  ADMIN")
    header_run.bold = True
    header_run.font.size = Pt(8)
    header_run.font.color.rgb = RGBColor.from_string(_BRAND_BLUE)

    title = document.add_paragraph()
    title.paragraph_format.space_after = Pt(2)
    title_run = title.add_run("Laporan Daftar Pengguna")
    title_run.bold = True
    title_run.font.size = Pt(22)
    title_run.font.color.rgb = RGBColor.from_string(_BRAND_BLUE)

    subtitle = document.add_paragraph("Data akun Buyer dan Seller")
    subtitle.paragraph_format.space_after = Pt(3)
    subtitle.runs[0].font.size = Pt(10)
    subtitle.runs[0].font.color.rgb = RGBColor.from_string("566579")

    generated = document.add_paragraph(f"Diekspor pada {generated_at}")
    generated.paragraph_format.space_after = Pt(12)
    generated.runs[0].font.size = Pt(8)
    generated.runs[0].font.color.rgb = RGBColor.from_string("697789")

    summary_labels = ("Total akun", "Buyer", "Seller", "Aktif", "Status lain")
    summary_values = _summary(users)
    summary_table = document.add_table(rows=1, cols=len(summary_labels))
    summary_table.alignment = WD_TABLE_ALIGNMENT.CENTER
    summary_table.autofit = False
    summary_cells = summary_table.rows[0].cells
    for cell, label, value in zip(summary_cells, summary_labels, summary_values):
        cell.width = Inches(2)
        cell.vertical_alignment = WD_CELL_VERTICAL_ALIGNMENT.CENTER
        _set_cell_shading(cell, _PALE_BLUE)
        _set_cell_margins(cell, 100)
        paragraph = cell.paragraphs[0]
        paragraph.alignment = WD_ALIGN_PARAGRAPH.CENTER
        label_run = paragraph.add_run(f"{label}\n")
        label_run.font.size = Pt(8)
        label_run.font.color.rgb = RGBColor.from_string("566579")
        value_run = paragraph.add_run(str(value))
        value_run.bold = True
        value_run.font.size = Pt(14)
        value_run.font.color.rgb = RGBColor.from_string(_BRAND_BLUE)
    document.add_paragraph().paragraph_format.space_after = Pt(2)

    table = document.add_table(rows=1, cols=len(_HEADERS))
    table.alignment = WD_TABLE_ALIGNMENT.CENTER
    table.autofit = False
    table.style = "Table Grid"
    widths = (1.35, 1.55, 2.2, 1.2, 0.95, 1.05, 1.65)
    header_row = table.rows[0]
    _set_repeat_table_header(header_row)
    for cell, label, width in zip(header_row.cells, _HEADERS, widths):
        cell.width = Inches(width)
        cell.vertical_alignment = WD_CELL_VERTICAL_ALIGNMENT.CENTER
        _set_cell_shading(cell, _BRAND_BLUE)
        _set_cell_margins(cell)
        paragraph = cell.paragraphs[0]
        paragraph.alignment = WD_ALIGN_PARAGRAPH.CENTER
        run = paragraph.add_run(label)
        run.bold = True
        run.font.size = Pt(8)
        run.font.color.rgb = RGBColor(255, 255, 255)

    for index, values in enumerate(_rows(users)):
        row = table.add_row()
        row_properties = row._tr.get_or_add_trPr()
        row_properties.append(OxmlElement("w:cantSplit"))
        for cell, value, width in zip(row.cells, values, widths):
            cell.width = Inches(width)
            cell.vertical_alignment = WD_CELL_VERTICAL_ALIGNMENT.CENTER
            _set_cell_margins(cell)
            if index % 2:
                _set_cell_shading(cell, _PALE_BLUE)
            paragraph = cell.paragraphs[0]
            paragraph.paragraph_format.keep_together = True
            paragraph.add_run(value)
    _set_table_borders(table)

    footer = section.footer.paragraphs[0]
    footer.alignment = WD_ALIGN_PARAGRAPH.CENTER
    footer_run = footer.add_run(
        f"Economy Digital  |  Dicetak {generated_at}  |  Halaman "
    )
    footer_run.font.size = Pt(8)
    footer_run.font.color.rgb = RGBColor.from_string("697789")
    _add_page_field(footer, "PAGE")

    output = BytesIO()
    document.save(output)
    return output.getvalue()


def _pdf_footer(canvas: Any, document: Any) -> None:
    canvas.saveState()
    page_width, _ = landscape(A4)
    canvas.setStrokeColor(colors.HexColor(f"#{_GRID_BLUE}"))
    canvas.setLineWidth(0.5)
    canvas.line(12 * mm, 10 * mm, page_width - 12 * mm, 10 * mm)
    canvas.setFillColor(colors.HexColor("#697789"))
    canvas.setFont("Helvetica", 7)
    canvas.drawString(12 * mm, 6 * mm, "Economy Digital  |  Laporan Super Admin")
    canvas.drawRightString(page_width - 12 * mm, 6 * mm, f"Halaman {document.page}")
    canvas.restoreState()


def build_users_pdf(users: list[dict[str, Any]]) -> bytes:
    output = BytesIO()
    document = SimpleDocTemplate(
        output,
        pagesize=landscape(A4),
        rightMargin=12 * mm,
        leftMargin=12 * mm,
        topMargin=14 * mm,
        bottomMargin=16 * mm,
        title="Laporan Daftar Pengguna",
        author="Economy Digital",
    )
    base_styles = getSampleStyleSheet()
    title_style = ParagraphStyle(
        "ExportTitle",
        parent=base_styles["Heading1"],
        fontName="Helvetica-Bold",
        fontSize=20,
        leading=24,
        textColor=colors.HexColor(f"#{_BRAND_BLUE}"),
        spaceAfter=2,
    )
    subtitle_style = ParagraphStyle(
        "ExportSubtitle",
        parent=base_styles["BodyText"],
        fontSize=9,
        leading=12,
        textColor=colors.HexColor("#566579"),
        spaceAfter=2,
    )
    cell_style = ParagraphStyle(
        "ExportCell",
        parent=base_styles["BodyText"],
        fontName="Helvetica",
        fontSize=7,
        leading=9,
        textColor=colors.HexColor("#263445"),
        wordWrap="CJK",
    )
    header_style = ParagraphStyle(
        "ExportHeader",
        parent=cell_style,
        fontName="Helvetica-Bold",
        textColor=colors.white,
        alignment=TA_CENTER,
    )
    summary_style = ParagraphStyle(
        "ExportSummary",
        parent=cell_style,
        alignment=TA_CENTER,
        leading=12,
    )

    summary_labels = ("Total akun", "Buyer", "Seller", "Aktif", "Status lain")
    summary_values = _summary(users)
    summary = Table(
        [[
            Paragraph(
                f"<font color='#566579'>{escape(label)}</font><br/>"
                f"<font color='#{_BRAND_BLUE}' size='12'><b>{value}</b></font>",
                summary_style,
            )
            for label, value in zip(summary_labels, summary_values)
        ]],
        colWidths=[54.6 * mm] * len(summary_labels),
    )
    summary.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), colors.HexColor(f"#{_PALE_BLUE}")),
                ("BOX", (0, 0), (-1, -1), 0.5, colors.HexColor(f"#{_GRID_BLUE}")),
                ("INNERGRID", (0, 0), (-1, -1), 0.5, colors.HexColor(f"#{_GRID_BLUE}")),
                ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
                ("TOPPADDING", (0, 0), (-1, -1), 7),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 7),
            ]
        )
    )

    data = [[Paragraph(escape(label), header_style) for label in _HEADERS]]
    data.extend(
        [Paragraph(escape(value), cell_style) for value in row]
        for row in _rows(users)
    )
    table = Table(
        data,
        colWidths=[40 * mm, 38 * mm, 53 * mm, 28 * mm, 25 * mm, 26 * mm, 63 * mm],
        repeatRows=1,
        hAlign="LEFT",
    )
    table.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor(f"#{_BRAND_BLUE}")),
                ("GRID", (0, 0), (-1, -1), 0.4, colors.HexColor(f"#{_GRID_BLUE}")),
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
                ("LEFTPADDING", (0, 0), (-1, -1), 5),
                ("RIGHTPADDING", (0, 0), (-1, -1), 5),
                ("TOPPADDING", (0, 0), (-1, -1), 6),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 6),
                (
                    "ROWBACKGROUNDS",
                    (0, 1),
                    (-1, -1),
                    [colors.white, colors.HexColor(f"#{_PALE_BLUE}")],
                ),
            ]
        )
    )
    document.build(
        [
            Paragraph("Laporan Daftar Pengguna", title_style),
            Paragraph("Data akun Buyer dan Seller", subtitle_style),
            Paragraph(f"Diekspor pada {_exported_at()}", subtitle_style),
            Spacer(1, 7),
            summary,
            Spacer(1, 12),
            table,
        ],
        onFirstPage=_pdf_footer,
        onLaterPages=_pdf_footer,
    )
    return output.getvalue()
