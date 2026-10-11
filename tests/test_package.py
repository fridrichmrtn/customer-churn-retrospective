"""Focused checks for result corruption and local PDF/OCR path handling."""
import csv
import importlib.util
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, ROOT / path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


checks = load("checks", "code/check-results.py")
ingestion = load("ingestion", "code/preprocessing/ingestion-pipeline.py")


class PackageTests(unittest.TestCase):
    def test_supplied_results(self):
        self.assertTrue(checks.check_results().startswith("PASS"))

    def test_corrupt_results_are_rejected(self):
        cases = [("prevalence-regression-centered-full.csv", "estimate", "nan"),
                 ("prevalence-regression-centered-full.csv", "label", "wrong topic"),
                 ("marginal-effects-centered-full.csv", "contrast", "unknown"),
                 ("marginal-effects-centered-focal.csv", "ci_low", "-999")]
        for filename, column, value in cases:
            with self.subTest(filename=filename, column=column), tempfile.TemporaryDirectory() as tmp:
                shutil.copytree(ROOT / "data", Path(tmp) / "data")
                path = Path(tmp) / "data/stm-perspectives/047-topics" / filename
                with path.open(newline="") as stream:
                    reader = csv.DictReader(stream)
                    rows = list(reader)
                    columns = reader.fieldnames
                rows[0][column] = value
                with path.open("w", newline="") as stream:
                    writer = csv.DictWriter(stream, fieldnames=columns)
                    writer.writeheader()
                    writer.writerows(rows)
                with self.assertRaises(ValueError):
                    checks.check_results(tmp)

    def test_missing_input_is_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaises(FileNotFoundError):
                checks.check_results(tmp)

    def test_pdf_discovery(self):
        with tempfile.TemporaryDirectory(prefix="PDF paths with spaces ") as tmp:
            directory = Path(tmp)
            for name in ("1.pdf", "2.PDF", "article.pdf", "999.pdf", "01.pdf", "notes.txt"):
                (directory / name).touch()
            found, missing, unexpected = ingestion.discover_pdfs([1, 2, 3], str(directory))
            self.assertEqual(set(found), {"1", "2"})
            self.assertEqual(missing, ["3"])
            self.assertEqual(unexpected, ["01.pdf", "999.pdf", "article.pdf"])
            (directory / "1.PDF").touch()
            with self.assertRaises(ValueError):
                ingestion.discover_pdfs([1], directory)

    def test_ocr_stub_with_spaces_and_failure(self):
        # This exercises argument passing and failure cleanup, not real OCR.
        with tempfile.TemporaryDirectory(prefix="OCR paths with spaces ") as tmp:
            directory = Path(tmp)
            pdf = directory / "1.pdf"
            pdf.touch()
            language = directory / "language data"
            language.mkdir()
            (language / "eng.traineddata").touch()
            stub = directory / "stub gs"
            stub.write_text("#!/usr/bin/env python3\nimport os, sys\nfrom pathlib import Path\n"
                            "assert Path(os.environ['TESSDATA_PREFIX'], 'eng.traineddata').is_file()\n"
                            "assert Path(sys.argv[-1]).is_file()\n"
                            "output = next(a.split('=', 1)[1] for a in sys.argv if a.startswith('-sOutputFile='))\n"
                            "Path(output).write_text('stub OCR text')\n")
            stub.chmod(0o755)
            output = ingestion.pdf2txt(pdf, directory / "output text", stub, language)
            self.assertEqual(output.read_text(), "stub OCR text")
            stub.write_text("#!/usr/bin/env python3\nimport sys\nfrom pathlib import Path\n"
                            "output = next(a.split('=', 1)[1] for a in sys.argv if a.startswith('-sOutputFile='))\n"
                            "Path(output).write_text('partial OCR output')\nraise SystemExit(2)\n")
            with self.assertRaises(subprocess.CalledProcessError):
                ingestion.pdf2txt(pdf, output.parent, stub, language)
            self.assertEqual(output.read_text(), "stub OCR text")
            self.assertFalse(output.with_suffix(".txt.pending").exists())


if __name__ == "__main__":
    unittest.main()
