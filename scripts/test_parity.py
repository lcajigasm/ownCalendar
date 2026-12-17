# SPDX-License-Identifier: MPL-2.0
import csv
from io import StringIO
import unittest

from bs4 import BeautifulSoup
from scripts.check_parity import fingerprint, sections, worksheet


class WorksheetTests(unittest.TestCase):
    def test_fragment_and_hierarchy_changes_without_text_changes(self):
        def digest(markup):
            return fingerprint(BeautifulSoup("<article>" + markup + "</article>", "html.parser"))
        original = digest('<h2>View</h2><h3 id="day">Day</h3>')
        self.assertNotEqual(original, digest('<h2>View</h2><h3 id="new">Day</h3>'))
        self.assertNotEqual(original, digest('<h2>View</h2><h2 id="day">Day</h2>'))
        self.assertEqual(original, digest('<nav>Next</nav><h2>View</h2><h3 id="day">Day</h3>'))

    def test_nested_and_repeated_sections(self):
        page = BeautifulSoup("""
          <article><h2 id="view">View<a class="hash-link">#</a></h2>
          <h3 id="day 1">Day</h3><h3>Day</h3><nav><h3>Back</h3></nav></article>""", "html.parser")
        fingerprint(page)
        entries = list(sections(page.article))
        self.assertEqual(len(set(key for key, _, _ in entries)), 3)
        self.assertEqual([(label, link) for _, label, link in entries],
                         [("View", "#view"), ("View / Day", "#day%201"), ("View / Day", "")])

    def test_empty_chapter_and_unsafe_input(self):
        file = StringIO()
        text = """| [B01](https://b.example/) | Mac | Día | 03 | — |
| [F15](https://f.example/) | Web | Reservas | 13 | — |"""
        data = {"https://b.example/": [], "https://f.example/": [("test", " =1+1", "#sample")]}
        self.assertEqual(worksheet(file, data, text), 6)
        file.seek(0)
        rows = list(csv.DictReader(file))
        self.assertEqual(len({(r["ID"], r["Red"]) for r in rows}), 6)
        self.assertEqual(rows[0]["Producto"], "BusyCal")
        self.assertEqual(rows[-1]["Producto"], "Fantastical")
        self.assertEqual(rows[-1]["Enlace"], "https://f.example/#sample")
        self.assertEqual(rows[-1]["Apartado"], "' =1+1")
        self.assertTrue(all(r["Estado"] == "Sin probar" and not r["Resultado"] for r in rows))
        with self.assertRaises(ValueError):
            worksheet(StringIO(), {}, text)
