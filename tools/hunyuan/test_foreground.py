import unittest
from pathlib import Path

from PIL import Image

from foreground import front_drawing, prepare_image, split_sheet


class ForegroundTests(unittest.TestCase):
    def test_shadow_does_not_join_the_boots(self):
        source = Path(__file__).resolve().parents[1] / "charkit/src/claude_trooper/front.png"
        with Image.open(source) as drawing:
            alpha = prepare_image(drawing).getchannel("A")
        self.assertLess(alpha.getpixel((alpha.width // 2, int(0.86 * alpha.height))), 32)
        self.assertEqual(alpha.getpixel((alpha.width // 2, int(0.40 * alpha.height))), 255)

    def test_transparent_drawing_keeps_opaque_white(self):
        drawing = Image.new("RGBA", (64, 64))
        drawing.paste((255, 255, 255, 255), (24, 8, 40, 56))
        alpha = prepare_image(drawing).getchannel("A")
        self.assertEqual(alpha.histogram()[255], 16 * 48)

    def test_empty_drawing_is_rejected(self):
        with self.assertRaises(ValueError):
            prepare_image(Image.new("RGB", (64, 64), "white"))

    def test_single_drawing_is_not_a_sheet(self):
        source = Path(__file__).resolve().parents[1] / "charkit/src/claude_trooper/front.png"
        with Image.open(source) as drawing:
            self.assertIsNone(split_sheet(drawing))

    def test_turnaround_sheet_splits_into_four_views(self):
        # Four figures of one height on a plain backdrop: wide, narrow, wide, narrow.
        sheet = Image.new("RGB", (900, 300), "white")
        for left, width in ((20, 240), (330, 60), (460, 240), (770, 60)):
            sheet.paste((180, 120, 90), (left, 40, left + width, 260))
        views = split_sheet(sheet)
        self.assertEqual(list(views), ["front", "left", "back", "right"])
        for view, width in zip(views.values(), (240, 60, 240, 60)):   # The outline is feathered by a few pixels.
            self.assertLess(abs(view.width - width), 6)
            self.assertLess(abs(view.height - 220), 6)
        self.assertEqual(front_drawing(sheet).getchannel("A").getextrema(), (0, 255))
        self.assertLess(front_drawing(sheet).width, 260)

    def test_figures_of_different_heights_are_not_a_sheet(self):
        sheet = Image.new("RGB", (900, 300), "white")
        for left, top in ((20, 40), (330, 40), (460, 200), (770, 40)):
            sheet.paste((180, 120, 90), (left, top, left + 60, 260))
        self.assertIsNone(split_sheet(sheet))


if __name__ == "__main__":
    unittest.main()
