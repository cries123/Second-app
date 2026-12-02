#!/usr/bin/env python3
"""Builds docs/Hulljack_Game_Design.pdf (the game design document).

Usage: python3 tools/build_design_doc.py      (run from the project root)
Needs: reportlab
"""
import os

from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER
from reportlab.lib.pagesizes import letter
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import inch
from reportlab.platypus import (BaseDocTemplate, CondPageBreak, Frame, Image, KeepTogether, NextPageTemplate, PageBreak,
                                PageTemplate, Paragraph, Spacer, Table, TableStyle)
from reportlab.platypus.flowables import Flowable
from reportlab.platypus.tableofcontents import TableOfContents

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "docs", "Hulljack_Game_Design.pdf")
IMG = os.path.join(ROOT, "docs", "img")
CONCEPT = os.path.join(ROOT, "docs", "concepts")

TITLE = "HULLJACK"
VERSION = "Draft 0.8  ·  2 December 2026"

NAVY = colors.HexColor("#0b1720")
DEEP = colors.HexColor("#102a33")
TEAL = colors.HexColor("#12a88c")
TEAL_D = colors.HexColor("#0c6f5e")
AMBER = colors.HexColor("#c98a12")
RED = colors.HexColor("#b83a2a")
INK = colors.HexColor("#1c2428")
GREY = colors.HexColor("#5d6a70")
RULE = colors.HexColor("#cfd8dc")
PALE = colors.HexColor("#eef4f4")
PALE2 = colors.HexColor("#f7fafa")

W, H = letter
MARGIN = 0.85 * inch
CONTENT_W = W - 2 * MARGIN

S = {
    "body": ParagraphStyle("body", fontName="Helvetica", fontSize=10, leading=14.2, textColor=INK, spaceAfter=7),
    "lead": ParagraphStyle("lead", fontName="Helvetica", fontSize=11.5, leading=16.5, textColor=INK, spaceAfter=10),
    "h1": ParagraphStyle("h1", fontName="Helvetica-Bold", fontSize=20, leading=24, textColor=NAVY, spaceBefore=4, spaceAfter=4),
    "h2": ParagraphStyle("h2", fontName="Helvetica-Bold", fontSize=12.5, leading=16, textColor=TEAL_D, spaceBefore=12, spaceAfter=5),
    "h3": ParagraphStyle("h3", fontName="Helvetica-Bold", fontSize=10.5, leading=14, textColor=INK, spaceBefore=6, spaceAfter=3),
    "bullet": ParagraphStyle("bullet", fontName="Helvetica", fontSize=10, leading=14, textColor=INK, leftIndent=14, bulletIndent=3, spaceAfter=3.5),
    "cell": ParagraphStyle("cell", fontName="Helvetica", fontSize=8.8, leading=11.6, textColor=INK),
    "cellb": ParagraphStyle("cellb", fontName="Helvetica-Bold", fontSize=8.8, leading=11.6, textColor=INK),
    "cellh": ParagraphStyle("cellh", fontName="Helvetica-Bold", fontSize=8.8, leading=11.6, textColor=colors.white),
    "caption": ParagraphStyle("caption", fontName="Helvetica-Oblique", fontSize=8.5, leading=11, textColor=GREY, spaceAfter=10, alignment=TA_CENTER),
    "note": ParagraphStyle("note", fontName="Helvetica", fontSize=9.6, leading=13.4, textColor=INK),
    "toc1": ParagraphStyle("toc1", fontName="Helvetica", fontSize=10.5, leading=17, textColor=INK),
    "kicker": ParagraphStyle("kicker", fontName="Helvetica-Bold", fontSize=8.5, leading=11, textColor=TEAL_D, spaceAfter=2),
}


def esc(t):
    return t.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


class SectionRule(Flowable):
    def __init__(self, width):
        super().__init__()
        self.width = width
        self.height = 8

    def draw(self):
        self.canv.setStrokeColor(TEAL)
        self.canv.setLineWidth(2.2)
        self.canv.line(0, 4, 46, 4)
        self.canv.setStrokeColor(RULE)
        self.canv.setLineWidth(0.6)
        self.canv.line(52, 4, self.width, 4)


class LoopDiagram(Flowable):
    """The five-stage core loop as a row of boxes with arrows."""

    def __init__(self, width):
        super().__init__()
        self.width = width
        self.height = 92

    def draw(self):
        c = self.canv
        stages = [("1  DOCK", "Pick a boat,\nload out, crew up"), ("2  DIVE", "Launch into the\ntrench, run quiet"),
                  ("3  RAID", "Loot wrecks,\nfight what lives there"), ("4  STEAL", "Cripple, board,\ntake their boat"),
                  ("5  EXTRACT", "Reach a buoy with\nwhat you hold")]
        gap = 12
        bw = (self.width - gap * 4) / 5.0
        for i, (name, desc) in enumerate(stages):
            x = i * (bw + gap)
            c.setFillColor(NAVY if i != 3 else TEAL_D)
            c.roundRect(x, 22, bw, 62, 5, stroke=0, fill=1)
            c.setFillColor(colors.white)
            c.setFont("Helvetica-Bold", 10.5)
            c.drawCentredString(x + bw / 2, 66, name)
            c.setFont("Helvetica", 7.6)
            c.setFillColor(colors.HexColor("#cfe7e2"))
            for j, line in enumerate(desc.split("\n")):
                c.drawCentredString(x + bw / 2, 50 - j * 10, line)
            if i < 4:
                ax = x + bw + 1.5
                c.setStrokeColor(TEAL)
                c.setFillColor(TEAL)
                c.setLineWidth(1.6)
                c.line(ax, 53, ax + gap - 5, 53)
                p = c.beginPath()
                p.moveTo(ax + gap - 2, 53)
                p.lineTo(ax + gap - 7, 56.5)
                p.lineTo(ax + gap - 7, 49.5)
                p.close()
                c.drawPath(p, stroke=0, fill=1)
        # Return arrow under the row.
        c.setStrokeColor(GREY)
        c.setLineWidth(1.0)
        c.setDash(3, 3)
        c.line(bw / 2, 22, bw / 2, 9)
        c.line(bw / 2, 9, self.width - bw / 2, 9)
        c.line(self.width - bw / 2, 9, self.width - bw / 2, 22)
        c.setDash()
        c.setFillColor(GREY)
        c.setFont("Helvetica-Oblique", 7.5)
        c.drawCentredString(self.width / 2, 0, "back to the drydock with more (or less) than you left with")


def H1(text, kicker=None):
    out = [CondPageBreak(2.6 * inch), Spacer(1, 10)]
    if kicker:
        k = Paragraph(esc(kicker.upper()), S["kicker"])
        k.keepWithNext = True
        out.append(k)
    p = Paragraph(esc(text), S["h1"])
    p._toc = text
    p.keepWithNext = True
    rule = SectionRule(CONTENT_W)
    rule.keepWithNext = True
    sp = Spacer(1, 8)
    sp.keepWithNext = True
    out += [p, rule, sp]
    return out


def H2(text):
    p = Paragraph(esc(text), S["h2"])
    p.keepWithNext = True
    return p


def H3(text):
    return Paragraph(esc(text), S["h3"])


def P(text, style="body"):
    return Paragraph(text, S[style])


def B(items):
    return [Paragraph(t, S["bullet"], bulletText="•") for t in items]


def table(rows, widths, header=True, zebra=True, bold_first=True):
    data = []
    for r, row in enumerate(rows):
        line = []
        for cidx, cell in enumerate(row):
            if header and r == 0:
                st = S["cellh"]
            elif bold_first and cidx == 0:
                st = S["cellb"]
            else:
                st = S["cell"]
            line.append(Paragraph(cell, st))
        data.append(line)
    total = sum(widths)
    widths = [w / total * CONTENT_W for w in widths]
    t = Table(data, colWidths=widths, repeatRows=1 if header else 0)
    style = [
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("LEFTPADDING", (0, 0), (-1, -1), 6), ("RIGHTPADDING", (0, 0), (-1, -1), 6),
        ("TOPPADDING", (0, 0), (-1, -1), 4.5), ("BOTTOMPADDING", (0, 0), (-1, -1), 4.5),
        ("LINEBELOW", (0, 0), (-1, -1), 0.4, RULE),
    ]
    if header:
        style += [("BACKGROUND", (0, 0), (-1, 0), NAVY)]
    if zebra:
        for r in range(1 if header else 0, len(rows)):
            if (r % 2) == 0:
                style.append(("BACKGROUND", (0, r), (-1, r), PALE2))
    t.setStyle(TableStyle(style))
    t.spaceBefore = 2
    t.spaceAfter = 9
    return t


def callout(title, text, color=TEAL):
    inner = [[Paragraph("<b>%s</b>" % esc(title), S["note"])], [Paragraph(text, S["note"])]]
    t = Table(inner, colWidths=[CONTENT_W - 16])
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, -1), PALE),
        ("LINEBEFORE", (0, 0), (0, -1), 3, color),
        ("LEFTPADDING", (0, 0), (-1, -1), 11), ("RIGHTPADDING", (0, 0), (-1, -1), 10),
        ("TOPPADDING", (0, 0), (-1, 0), 8), ("BOTTOMPADDING", (0, 0), (-1, 0), 1),
        ("TOPPADDING", (0, 1), (-1, 1), 1), ("BOTTOMPADDING", (0, 1), (-1, 1), 9),
    ]))
    return KeepTogether([Spacer(1, 4), t, Spacer(1, 9)])


def figure(name, caption, width=CONTENT_W):
    path = os.path.join(IMG, name)
    img = Image(path, width=width, height=width * 9.0 / 16.0)
    return KeepTogether([img, Spacer(1, 4), Paragraph(esc(caption), S["caption"])])


def target(name, title, focus):
    """A concept image with its title and the points it sets."""
    w = CONTENT_W * 0.46
    img = Image(os.path.join(CONCEPT, name), width=w, height=w * 781.0 / 1400.0)
    text = [Paragraph("<b>%s</b>" % esc(title), S["h3"])] + [Paragraph(t, S["bullet"], bulletText="\u2022") for t in focus]
    t = Table([[img, text]], colWidths=[w + 10, CONTENT_W - w - 10])
    t.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"), ("LEFTPADDING", (0, 0), (-1, -1), 0),
                           ("RIGHTPADDING", (0, 0), (-1, -1), 0), ("TOPPADDING", (0, 0), (-1, -1), 0),
                           ("BOTTOMPADDING", (0, 0), (-1, -1), 10)]))
    return KeepTogether([t])


def figure_pair(a, b, caption):
    w = (CONTENT_W - 8) / 2.0
    t = Table([[Image(os.path.join(IMG, a), width=w, height=w * 9 / 16.0), Image(os.path.join(IMG, b), width=w, height=w * 9 / 16.0)]],
              colWidths=[w + 4, w + 4])
    t.setStyle(TableStyle([("LEFTPADDING", (0, 0), (-1, -1), 0), ("RIGHTPADDING", (0, 0), (-1, -1), 0),
                           ("TOPPADDING", (0, 0), (-1, -1), 0), ("BOTTOMPADDING", (0, 0), (-1, -1), 0),
                           ("ALIGN", (1, 0), (1, 0), "RIGHT")]))
    return KeepTogether([t, Spacer(1, 4), Paragraph(esc(caption), S["caption"])])


# ---------------------------------------------------------------- page furniture

def on_cover(c, doc):
    c.saveState()
    c.setFillColor(NAVY)
    c.rect(0, 0, W, H, stroke=0, fill=1)
    img = os.path.join(IMG, "prototype_helm.jpg")
    ih = W * 9.0 / 16.0
    c.drawImage(img, 0, H - ih - 60, width=W, height=ih)
    c.setFillColor(colors.Color(0.043, 0.09, 0.125, alpha=0.55))
    c.rect(0, H - ih - 60, W, ih, stroke=0, fill=1)
    c.setFillColor(NAVY)
    c.rect(0, H - 60, W, 60, stroke=0, fill=1)
    c.setFillColor(TEAL)
    c.rect(MARGIN, 305, 54, 4, stroke=0, fill=1)
    c.setFillColor(colors.white)
    c.setFont("Helvetica-Bold", 44)
    c.drawString(MARGIN, 252, TITLE)
    c.setFont("Helvetica", 15)
    c.setFillColor(colors.HexColor("#9fd9cd"))
    c.drawString(MARGIN, 224, "co-op underwater extraction")
    c.setFillColor(colors.white)
    c.setFont("Helvetica-Bold", 17)
    c.drawString(MARGIN, 178, "Game Design Document")
    c.setFont("Helvetica", 12.5)
    c.setFillColor(colors.HexColor("#cfe7e2"))
    c.drawString(MARGIN, 158, "Every feature and how it works: the co-op underwater extraction shooter")
    c.drawString(MARGIN, 141, "where the best loot in the trench is the other crew's submarine.")
    c.setFont("Helvetica", 10)
    c.setFillColor(colors.HexColor("#8fa6a8"))
    c.drawString(MARGIN, 84, VERSION)
    c.drawString(MARGIN, 69, "Status: design on paper. A small solo prototype exists; see section 22 for what is and is not built.")
    c.setFont("Helvetica-Bold", 9)
    c.setFillColor(colors.HexColor("#9fd9cd"))
    c.drawString(MARGIN, H - 36, "DESIGN DOCUMENT")
    c.restoreState()


def on_page(c, doc):
    c.saveState()
    c.setStrokeColor(RULE)
    c.setLineWidth(0.6)
    c.line(MARGIN, H - 0.6 * inch, W - MARGIN, H - 0.6 * inch)
    c.setFont("Helvetica-Bold", 8)
    c.setFillColor(TEAL_D)
    c.drawString(MARGIN, H - 0.5 * inch, TITLE)
    c.setFont("Helvetica", 8)
    c.setFillColor(GREY)
    c.drawRightString(W - MARGIN, H - 0.5 * inch, "Game Design Document  ·  " + VERSION)
    c.line(MARGIN, 0.62 * inch, W - MARGIN, 0.62 * inch)
    c.drawString(MARGIN, 0.45 * inch, "Numbers are starting values to be tuned in playtests.")
    c.drawRightString(W - MARGIN, 0.45 * inch, "Page %d" % doc.page)
    c.restoreState()


class Doc(BaseDocTemplate):
    def __init__(self, filename):
        super().__init__(filename, pagesize=letter, leftMargin=MARGIN, rightMargin=MARGIN,
                         topMargin=0.85 * inch, bottomMargin=0.85 * inch,
                         title="Hulljack: Game Design Document",
                         author="Design draft", subject="Features and functionality")
        frame = Frame(MARGIN, 0.8 * inch, CONTENT_W, H - 1.6 * inch, id="f", leftPadding=0, rightPadding=0, topPadding=0, bottomPadding=0)
        self.addPageTemplates([
            PageTemplate(id="cover", frames=[frame], onPage=on_cover),
            PageTemplate(id="page", frames=[frame], onPage=on_page),
        ])
        self._sec = 0

    def afterFlowable(self, flowable):
        if isinstance(flowable, Paragraph) and hasattr(flowable, "_toc"):
            key = "sec%d" % id(flowable)
            self.canv.bookmarkPage(key)
            self.canv.addOutlineEntry(flowable._toc, key, level=0)
            self.notify("TOCEntry", (0, flowable._toc, self.page, key))


# ---------------------------------------------------------------- content

def build():
    st = []
    st += [NextPageTemplate("page"), PageBreak()]

    # Contents
    st += [Paragraph("Contents", S["h1"]), SectionRule(CONTENT_W), Spacer(1, 6)]
    toc = TableOfContents()
    toc.levelStyles = [S["toc1"]]
    toc.dotsMinLevel = 0
    st += [toc, PageBreak()]

    # 1 ------------------------------------------------------------
    st += H1("1. The game on one page", "Overview")
    st.append(callout("What changed in drafts 0.4 and 0.5",
                      "<b>Insurance</b> pays out after a three-hour real-time wait (section 13). "
                      "<b>The helm</b> gets a windshield in the same view as its instruments, and controllable headlights (section 5). "
                      "<b>Accessibility:</b> a decibel meter, directional vibration indicators and sound captions show the noise that players would otherwise have to hear (section 6). "
                      "Draft 0.5 records as decided the co-op sharing and revive rules, what insurance returns, and visible headlights (section 23). "
                      "Draft 0.6 updates the checklist: the co-op foundation (milestone M1) is now built. "
                      "Draft 0.7 adds six concept images as visual targets (section 19). "
                      "Draft 0.8 marks the windshield helm, headlights and decibel dial as built in the prototype."))
    st.append(P("<b>Hulljack</b> is a first-person co-op extraction shooter set in a pitch-black ocean trench. "
                "Crews of one to four take a submarine they own out of a drydock, find their way by sonar, dive onto wrecks for loot, "
                "and fight or board rival crews. Whatever you get to an extraction buoy you keep, and that includes an enemy "
                "submarine if you can take it and sail it home.", "lead"))
    st.append(table([
        ["Item", "Design"],
        ["Genre", "First-person co-op extraction shooter with crewed submarines"],
        ["Crew size", "1 to 4 players per submarine"],
        ["Release order", "<b>First:</b> co-op. You and up to three friends against computer-run crews. <b>Second:</b> crews of players against each other."],
        ["Other boats in a raid", "Release 1: AI crews and wildlife. Release 2: 4 to 6 player crews (proposed), plus the AI crews"],
        ["Raid length", "About 35 minutes, then the trench becomes unsurvivable"],
        ["What you risk", "The submarine you brought, its cargo, and the gear you carry"],
        ["What you can win", "Loot, and other crews' submarines"],
        ["Platform", "PC, sold on Steam. The current prototype is built in Godot 4"],
    ], [1.1, 3.9]))
    st.append(H2("Design pillars"))
    st += B([
        "<b>The boat is your character.</b> You own it, name it, upgrade it, crew it, and can lose it. Progress lives in the hangar, not in a skill tree.",
        "<b>Sound is sight.</b> The ocean is black beyond the short reach of your headlights. You see by sonar, and using it tells everyone where you are. Every decision trades information for exposure.",
        "<b>Every fight has a prize.</b> Sinking a rival wastes the prize. The best outcome of combat is their boat in your drydock, so fights push toward crippling and boarding.",
        "<b>Jobs, not classes.</b> Nobody picks a role in a menu. The helm, sonar, weapons, engineering and dive bay are places in the boat, and whoever stands there does that job.",
        "<b>Dark, close and practical.</b> Tight steel corridors, red emergency light, water coming in. Fear comes from the situation, not from scripted scares.",
    ])
    st.append(H2("What makes it different"))
    st.append(P("Crewed-ship co-op, extraction looting and boarding each exist in other games. The combination here is new: "
                "the vehicle is the thing at stake, stealth is built on sound instead of sight, and the fight happens both between hulls and inside them. "
                "The closest references are the space game <i>Marauders</i>, which also lets players board and steal ships, and <i>Barotrauma</i>, a co-op submarine crew game."))
    st.append(P("<b>About the name.</b> Hulljack is hull plus hijack: boarding another crew's submarine and sailing it home, which is the signature move of this game."))

    # 2 ------------------------------------------------------------
    st += H1("2. The core loop", "Structure")
    st.append(LoopDiagram(CONTENT_W))
    st.append(Spacer(1, 12))
    st.append(table([
        ["Stage", "What the crew does", "The risk", "The reward"],
        ["Dock", "Choose a submarine from the hangar, load torpedoes and supplies, pick suits and weapons, take contracts, ready up.",
         "Everything you load can be lost.", "A better-prepared boat survives more."],
        ["Dive", "Launch from an insertion point, pick a route, run on passive sonar, decide when a ping is worth it.",
         "Being heard first.", "Reaching a wreck before anyone else."],
        ["Raid", "Park at a wreck, send divers out, clear what lives inside, cut open containers, haul loot back to the hold.",
         "Divers are away from the boat, and the boat is short-handed.", "Loot, intel and upgrade parts."],
        ["Steal", "Find a rival boat, cripple it, board by breach pod or airlock, win the fight inside, repair it and take the helm.",
         "Two crews in one hull; the loser leaves with nothing.", "Their submarine and its whole hold."],
        ["Extract", "Reach an extraction buoy and hold the signal until the lift arrives.",
         "The signal is loud and buoys are known to everyone.", "Everything aboard is banked for good."],
    ], [0.7, 2.4, 1.5, 1.4]))
    st.append(callout("Why the loop holds together",
                      "A raid is always a choice between three sources of value: wrecks (safe, slow, modest), other crews' cargo (risky, fast), "
                      "and other crews' boats (very risky, very large). A broke crew in a free starter boat can still win big by boarding, "
                      "which is the comeback mechanic the genre usually lacks."))

    # 3 ------------------------------------------------------------
    st += H1("3. The drydock (home base)", "Between raids")
    st.append(P("The drydock is a rusting ocean platform. It is a place you walk around in, not a menu, and your crew stands in it with you. "
                "Each station below is a physical spot on the platform."))
    st.append(table([
        ["Station", "What it does"],
        ["Hangar", "Shows every submarine you own in its berth. Pick the boat for the next raid, see its damage, name and paint it. Starts with two berths; more can be bought."],
        ["Workshop", "Install and remove upgrades, repair hull and systems (repairs cost credits and parts), restock torpedoes, decoys and breach pods."],
        ["Stash", "Your long-term grid storage for gear, loot and parts. Expandable."],
        ["Loadout bench", "Choose a dive suit, weapons, tools and consumables for the raid. Save loadouts as presets."],
        ["Traders", "Three proposed: the <b>Quartermaster</b> (suits, weapons, consumables), the <b>Shipwright</b> (hull parts, upgrades, torpedoes) and the <b>Fence</b> (buys loot, sells keycards and charts). Each has a reputation level that unlocks stock."],
        ["Contracts board", "Optional jobs for a raid: recover a named item, extract with a set amount of cargo, sink or steal a certain class of boat. Pays credits and reputation."],
        ["Insurance desk", "Insure a hull or individual gear before a raid. See section 13 for the rules."],
        ["Crew room", "Form a crew of up to four, assign who brings which boat, ready up. Solo and duo queues are separate options."],
        ["Launch gantry", "Starts the raid. The crew boards the chosen boat and it is lowered into the water."],
    ], [1.0, 4.0]))
    st.append(callout("The loaner",
                      "A crew with no boat can always take out a free Tier 1 loaner. It cannot be sold or upgraded, and it is worth only scrap to anyone who steals it. "
                      "Nobody is ever locked out of playing."))

    # 4 ------------------------------------------------------------
    st += H1("4. The trench (raid map)", "The world")
    st.append(P("One raid takes place in a single deep-ocean trench about four kilometres across. It is dark everywhere: beyond a few metres of "
                "floodlight, players know the world only through sonar. The map has depth as well as area, and deeper water holds better loot."))
    st.append(H2("Depth bands"))
    st.append(table([
        ["Band", "Depth", "Who can go there", "What is there"],
        ["Shelf", "0 to 200 m", "Every boat and suit", "Insertion points, small sites, most extraction buoys"],
        ["Slope", "200 to 600 m", "Tier 2 hulls and up; standard suits", "The oil rig's lower modules, the sunken submarine, container fields"],
        ["Floor", "Below 600 m", "Tier 3 hulls, or upgraded Tier 2; heavy suits", "The biolab, hydrothermal vents, the largest wildlife"],
    ], [0.7, 0.9, 1.6, 2.8]))
    st.append(P("Going below a hull's rated depth causes steady damage and leaks. This gates the richest areas behind better boats without a hard wall."))
    st.append(H2("Major points of interest"))
    st.append(table([
        ["Site", "Layout", "Loot focus", "Special hazard"],
        ["Collapsing oil rig", "Legs, flooded crew modules and a pump hall, spanning shelf to slope. The most open site and the easiest to approach.",
         "Industrial parts, tools, fuel cells, mid-value cargo", "Sections shift and fall during the raid, closing some routes and opening others."],
        ["Sunken nuclear submarine", "A huge military hull on its side: long corridors, a torpedo room, a reactor compartment.",
         "Weapons, armour plating, torpedo parts, military keycards", "Radiation zones that drain a timer unless the suit is shielded."],
        ["Abandoned biolab", "A sealed research station on the trench floor with pressure doors, labs and a server vault.",
         "Research data and prototypes, the highest values in the raid", "Still-active security drones, contaminated rooms, doors that need power or keycards."],
    ], [1.05, 1.75, 1.25, 1.45]))
    st.append(H2("Minor sites and terrain"))
    st += B([
        "<b>Container fields, a crashed transport, cable junctions:</b> quick, low-value stops that give early cargo.",
        "<b>Rock pinnacles and canyons:</b> block sonar, so they are cover. A boat behind rock does not show on a ping from the other side.",
        "<b>Hydrothermal vents:</b> constant noise that masks a boat sitting in it, and heat that damages suits.",
        "<b>Thermal layers:</b> a boundary at a set depth. Sound crossing it is weakened, so crews above and below hear each other poorly.",
        "<b>Silt beds:</b> sitting on the bottom is very quiet, but engines kick up silt that blinds floodlights.",
    ])
    st.append(H2("Raid clock and events"))
    st += B([
        "<b>Insertion:</b> crews start spread around the rim of the trench, far enough apart that nobody is in contact in the first minutes.",
        "<b>35-minute clock:</b> at 25 minutes a pressure-surge warning sounds. At 35 minutes anything still in the trench is lost.",
        "<b>Extraction buoys:</b> three or four per raid. Some are always open; some open late, work once, or need a paid signal flare.",
        "<b>Events:</b> a supply drop that is loud and contested, a leviathan passing through, a distress beacon from an AI salvage crew, power returning to a sealed section of a site.",
    ])

    # 5 ------------------------------------------------------------
    st += H1("5. Operating the submarine", "The boat")
    st.append(P("The inside of every submarine is a real space the crew walks around in. Controls are consoles at fixed places, so running the boat "
                "means being in the right room. A full crew covers every station at once; a small crew has to move between them."))
    st.append(table([
        ["Station", "Controls", "Why it matters"],
        ["Helm", "Engine order, rudder, depth and ballast, docking, silent running, headlights", "Where the boat goes and how loud it is"],
        ["Sonar", "Active ping, passive listening, classifying and marking contacts, the chart", "The crew's only eyes"],
        ["Weapons", "Loading tubes, firing and wire-guiding torpedoes, decoys, the deck turret on Tier 3", "Crippling targets and defending the boat"],
        ["Engineering", "Power routing, pumps, battery and engines, repairs to systems", "Keeps a damaged boat alive and moving"],
        ["Dive bay", "Moon pool and airlock, salvage winch, breach pod launch, cargo hold", "Getting divers, loot and boarders in and out"],
    ], [0.9, 2.5, 1.6]))
    st.append(P("On the smallest boat, helm, sonar and weapons share one console and engineering is a panel on the wall. Larger boats split them into separate rooms."))
    st.append(H2("Boat systems"))
    st += B([
        "<b>Propulsion:</b> two modes. Diesel is fast and loud. Electric is quiet and slow, and drains a battery that recharges on diesel or while stopped.",
        "<b>Depth control:</b> ballast tanks set depth. An emergency blow surfaces fast and is extremely loud. A crash dive is fast and risks overshooting the hull's rated depth.",
        "<b>Power budget:</b> engines, sonar, weapons and pumps share limited power. Engineering decides what gets it. Pumps at full power mean a slower boat.",
        "<b>Hull and compartments:</b> each compartment has its own integrity and can flood separately. Bulkhead doors contain flooding.",
        "<b>Cargo weight:</b> a full hold makes the boat slower to turn and slightly louder, so a rich boat is an easier target.",
        "<b>Lighting:</b> white for normal running, red for silent running, and emergency strobes when the hull is breached.",
    ])
    st.append(H2("The helm: windshield and instruments in one view"))
    st += B([
        "The helm seat faces a forward windshield. The sonar scope and the main instruments sit directly below and beside it, so the pilot sees the water ahead and the instruments in the same field of view without turning the camera.",
        "<b>Headlights</b> are switched from the helm. They light a short stretch of water ahead, roughly 30 to 40 metres, enough to avoid rock at low speed and to recognise wreckage. They do not replace sonar: at cruising speed an obstacle appears in the lights too late to avoid.",
        "Each class has its own forward view (proposed): a bubble canopy on the Sardine, a narrow armoured windshield on the Mako, a wide bridge window on the Leviathan.",
        "<b>Headlights can be seen.</b> A lit boat is visible by eye to divers and other boats at close range, so running dark is part of running silent. Lights switch off automatically when silent running is ordered and can be turned back on by hand.",
    ])
    st.append(P("The design intent is a smoother drive: the pilot no longer snaps between a wall of instruments and a window, and every reading stays on in-world equipment."))
    st.append(figure_pair("prototype_control.jpg", "prototype_helm.jpg",
                          "From the current prototype: the control room, and the sonar helm showing rocks, a wreck, the rival and the range at which the boat can be heard."))

    # 6 ------------------------------------------------------------
    st += H1("6. Sonar and stealth", "Core mechanic")
    st.append(P("Sonar is the heart of the game. There are two kinds, and the difference between them drives almost every decision at sea."))
    st.append(table([
        ["", "Passive (listening)", "Active (pinging)"],
        ["What you get", "The direction of anything loud. No distance. Better operators and equipment narrow the bearing.",
         "An exact picture of everything in range: terrain, wrecks, boats, torpedoes, large animals."],
        ["What it costs", "Nothing. It never gives you away.", "Every crew in the trench hears the ping and gets a fix on its source."],
        ["Limits", "Quiet things are invisible. Your own engine noise deafens you at speed.", "Blocked by rock. Weakened across a thermal layer. Short cooldown."],
    ], [0.9, 2.05, 2.05]))
    st.append(H2("What makes noise"))
    st.append(table([
        ["Source", "Loudness", "Notes"],
        ["Stopped, electric, silent running", "Almost none", "Heard only at very short range"],
        ["Electric drive, slow", "Low", "The normal way to move unseen"],
        ["Diesel, cruising", "Medium", "Heard across a good part of the trench"],
        ["Diesel, full speed", "High", "Heard by most crews"],
        ["Salvage winch, plasma cutting", "Medium, in bursts", "Raiding a wreck is never silent"],
        ["Gunfire inside a hull", "Medium", "A boarding fight advertises itself"],
        ["Torpedo launch and run", "High", "Gives a bearing to the shooter and the weapon"],
        ["Breach pod launch and cutting", "High", "The target's damage panel also shows where the pod is cutting"],
        ["Emergency blow, extraction signal", "Very high", "Heard by everyone"],
        ["Active ping", "Very high", "Exact fix on the source"],
    ], [1.9, 1.0, 2.6]))
    st.append(H2("Ways to hide"))
    st += B([
        "Run on electric, or stop and sit on the bottom.",
        "Keep rock between you and the threat, or cross a thermal layer.",
        "Park in a vent field and let its noise cover you.",
        "Launch a decoy: a noisemaker that sounds like a boat and draws torpedoes and attention.",
        "Let someone else ping. Their ping shows you the trench and only gives them away.",
        "Switch off the headlights when another boat or divers may be near.",
    ])
    st.append(H2("Seeing the noise: accessibility"))
    st.append(P("Stealth is built on sound, so everything a player needs to hear is also shown. These aids are part of the boat for every player, not an option hidden in a menu."))
    st.append(table([
        ["Aid", "Where", "What it shows"],
        ["Decibel meter", "Helm and engineering consoles", "The boat's own noise output right now, as a gauge and a number, with the range at which it can be heard. Rises visibly with engine speed, pumps, the winch and each ping."],
        ["Directional vibration indicators", "A ring of warning lights on the helm console, plus a faint edge-of-screen marker for crew away from it", "The direction of very loud, nearby events: an emergency blow, a breaching charge, a torpedo impact, a cutter working on your own hull."],
        ["Sound captions", "On-screen text, switchable", "Short labels for important sounds with a direction, such as a pump starting or footsteps on the deck above."],
    ], [1.3, 1.7, 2.5]))
    st.append(callout("The fairness rule",
                      "The indicators show only what a hearing player would notice by ear at that moment: loud, close events and the boat's own noise. "
                      "They never reveal quiet contacts or exact range. Finding those is still the sonar operator's job."))
    st.append(H2("The sonar operator's job"))
    st.append(P("A new contact starts as <i>unknown</i>. Holding it on the scope classifies it over a few seconds: wildlife, wreck, torpedo, or a boat and its class. "
                "The operator can mark contacts so the helm and weapons consoles show them. A skilled operator can tell a Tier 1 from a Tier 3 by sound alone, before anyone pings."))

    # 7 ------------------------------------------------------------
    st += H1("7. Submarine combat", "Boat against boat")
    st.append(P("Boat combat is slow, deliberate and mostly blind. The aim is rarely to sink the target: a sunk boat cannot be stolen. "
                "Weapons are built to disable particular systems so a crew can choose how to cripple a rival."))
    st.append(table([
        ["Weapon", "How it works", "Best use"],
        ["Wire-guided torpedo", "Steered from the weapons console while its wire is intact. Turning hard or going too far breaks the wire, after which it homes on noise.",
         "Precise hits on engines or ballast"],
        ["Unguided torpedo", "Cheap, fast, runs straight.", "Close range, or forcing a target to manoeuvre"],
        ["Depth charge / mine", "Dropped behind the boat; explodes on a timer or when something passes.", "Shaking a pursuer; denying a canyon"],
        ["Harpoon tether", "Fires a cable that locks onto a hull. The target cannot outrun you and the boats can be winched together.", "Setting up a boarding"],
        ["Deck turret (Tier 3)", "A short-range gun operated from inside.", "Divers, breach pods, wildlife"],
        ["Decoy", "A noisemaker that imitates a boat.", "Breaking a torpedo lock; faking a position"],
    ], [1.15, 2.75, 1.6]))
    st.append(H2("Damage model"))
    st.append(table([
        ["What is hit", "Effect", "Fixed by"],
        ["Hull plating", "A breach: water sprays in and the compartment floods.", "Welding the breach, then pumping"],
        ["Ballast tanks", "The boat cannot hold depth and slowly sinks or rises.", "Engineering repair"],
        ["Engines", "Top speed capped, or no propulsion at all.", "Engineering repair; spare parts for a full fix"],
        ["Sonar array", "The scope goes blind or shows ghosts.", "Engineering repair"],
        ["Pumps and power", "Flooding cannot be cleared; lights and consoles fail.", "Rerouting power; repair"],
    ], [1.1, 2.6, 1.8]))
    st += B([
        "<b>Flooding:</b> water adds weight. A boat with too much water aboard sinks to the floor regardless of its engines.",
        "<b>Sinking:</b> a fully flooded boat settles on the bottom. Its crew can leave in suits. Its hold stays lootable for the rest of the raid, but the boat itself is gone for everyone.",
        "<b>Ramming:</b> damages both boats. Useful only as a last resort or to pin a crippled target.",
    ])
    st.append(figure("prototype_flood.jpg", "From the current prototype: a hull breach under emergency lighting. The water spray is a placeholder effect.", CONTENT_W * 0.72))

    # 8 ------------------------------------------------------------
    st += H1("8. Boarding and breach pods", "Getting inside")
    st.append(P("Boarding turns a naval fight into a close-quarters gunfight inside the target. There are two ways in."))
    st.append(H2("Breach pods"))
    st += B([
        "A breach pod is a small two-seat capsule launched from a tube in the dive bay. Tier 2 boats carry one; Tier 3 boats carry two.",
        "It is steered over a short distance, so the attacking boat has to get close, usually after a tether or an engine hit.",
        "On contact it clamps to the hull and cuts through. Cutting takes about 8 seconds on Tier 1 plating, 15 on Tier 2 and 25 on Tier 3; armour upgrades add time.",
        "The cut is loud, and the defenders' damage panel shows exactly which compartment is being cut. They have those seconds to prepare.",
        "While the pod is clamped, its seal keeps water out. If it is knocked off or released, the hole it leaves floods.",
        "The pod is the boarders' way home too. If their own boat is lost while they are inside, the target is now their only ride.",
    ])
    st.append(H2("Swimming over"))
    st += B([
        "Divers leave by the moon pool and cross open water in suits. This is quiet and needs no pod, but they are exposed to turrets, propellers and wildlife.",
        "At the target they cut the outer airlock door with a plasma cutter (slow), or use a breaching charge on the hull (instant, loud, and it floods the compartment).",
        "This is the Tier 1 boat's only way to board, and the classic ambush on a crew that is busy raiding a wreck.",
    ])
    st.append(H2("What defenders can do"))
    st += B([
        "Close, lock or weld bulkhead doors to hold the boarders in one compartment.",
        "Flood the compartment being cut, on purpose, and fight in suits.",
        "Cut power to the lights and fight in the dark.",
        "Manoeuvre hard to throw off swimmers. This does not dislodge a clamped pod.",
        "Call divers back from the wreck. A boat with half its crew outside is the easiest to take.",
    ])
    st.append(H2("Fighting inside a hull"))
    st += B([
        "Bullets that miss can hole the plating. Each hole is a small leak, so a long firefight sinks the prize for both sides.",
        "Water level changes the fight: wading slows movement, and some weapons work badly or not at all when submerged.",
        "Consoles can be shot out, which damages the boat the attackers want to steal.",
        "Lighting follows the boat's state: white, red, strobing, or none.",
        "Downed crew can be revived by a crewmate for a short time.",
    ])

    # 9 ------------------------------------------------------------
    st += H1("9. On-foot gear and combat", "The diver")
    st.append(H2("Dive suits"))
    st.append(table([
        ["Suit", "Air", "Depth rating", "Protection", "Trade-off"],
        ["Light", "About 8 minutes", "Shelf only", "Low", "Fast and quiet; cheap to lose"],
        ["Standard", "About 15 minutes", "Shelf and slope", "Medium", "The all-round choice"],
        ["Heavy", "About 25 minutes", "All depths", "High, with radiation shielding as an upgrade", "Slow, loud footsteps, expensive"],
    ], [0.7, 1.0, 1.0, 1.5, 1.6]))
    st.append(P("Air only runs down outside a boat or in a flooded compartment. It refills aboard any boat with power, including an enemy's."))
    st.append(H2("Weapons and tools"))
    st.append(table([
        ["Item", "Type", "Role"],
        ["Speargun", "Weapon", "Silent, slow to reload, works fully underwater. The stealth choice."],
        ["Harpoon rifle", "Weapon", "Heavy single shot that pins a target or a small animal."],
        ["Needle carbine", "Weapon", "Automatic, works in air and water, loud. The standard firearm."],
        ["Compact shotgun", "Weapon", "Devastating inside a hull, useless in open water, and it holes plating."],
        ["Knife / shock baton", "Melee", "Silent kills and a last resort."],
        ["Plasma cutter", "Tool", "Cuts doors, containers and hull. Slow, bright, and a poor weapon."],
        ["Welding torch", "Tool", "Seals breaches, repairs systems, welds doors shut."],
        ["Breaching charge", "Consumable", "Instant entry through a door or hull, with flooding."],
        ["Hand sonar pinger", "Tool", "Shows the rooms and people around you through walls, and gives your position away."],
        ["Flares and glow sticks", "Consumable", "Light a room or mark a route."],
        ["Med injector, patch kit", "Consumable", "Heal, stop bleeding; patch a suit leak."],
    ], [1.2, 0.8, 3.5]))
    st.append(H2("Health and death"))
    st += B([
        "Health, bleeding and air are the three things that kill a diver. A torn suit leaks air until patched.",
        "A diver at zero health is downed and can be revived by a crewmate for a limited time.",
        "A dead diver's body keeps their gear. Crewmates can carry it back aboard, and so can enemies.",
        "There is no respawn inside a raid. A crew that loses a member finishes short-handed.",
    ])

    # 10 -----------------------------------------------------------
    st += H1("10. Raiding wrecks", "Player against environment")
    st.append(P("Wrecks are where steady income comes from. A wreck raid is a small expedition launched from the boat."))
    st += B([
        "<b>Approach:</b> the helm brings the boat alongside and holds position, or docks to a hard point if the site has one.",
        "<b>Exit:</b> divers leave by the moon pool. An optional tether line supplies air and a guide back, but limits range and can be cut.",
        "<b>Inside:</b> rooms are dark and partly flooded. Lights help you and reveal you.",
        "<b>Loot:</b> lockers and crates open by hand; safes and sealed rooms need cutting time; data cores need the room's power restored first.",
        "<b>Hauling:</b> small items go in the suit's pack. Large crates are clipped to the winch line and pulled up from the dive bay, which is noisy.",
        "<b>Leaving someone aboard:</b> a boat with nobody at the consoles is deaf and helpless. Deciding who stays is the central co-op choice.",
    ])
    st.append(H2("What lives in the wrecks"))
    st.append(table([
        ["Threat", "Where", "Behaviour"],
        ["Security drones", "Biolab, military submarine", "Patrol set routes, raise an alarm that seals doors"],
        ["Automated turrets", "Vaults and choke points", "Fixed; can be disabled by cutting power"],
        ["AI salvage divers", "Any site", "A rival AI crew working the same wreck; they fight for the loot"],
        ["Eels and swarm fish", "Flooded modules, vents", "Drawn to light and movement"],
        ["Site hazards", "Per site", "Collapse (rig), radiation (submarine), contamination (biolab)"],
    ], [1.2, 1.5, 2.8]))
    st.append(figure("prototype_bay.jpg", "From the current prototype: the dive bay with the moon pool, salvage winch and cargo rack.", CONTENT_W * 0.72))

    # 11 -----------------------------------------------------------
    st += H1("11. Grand theft submarine", "The signature feature")
    st.append(P("Taking another crew's boat home is the largest prize in the game. These are the proposed rules."))
    st.append(table([
        ["Step", "Rule"],
        ["1. Get aboard", "By breach pod or by swimming over (section 8)."],
        ["2. Clear the boat", "No living member of the owning crew is inside the hull. They may be dead, downed or outside in suits."],
        ["3. Break the captain's lock", "One boarder works the helm for about 20 seconds to override it. Taking damage interrupts the attempt."],
        ["4. Make it seaworthy", "Weld the breaches, pump the water, restore enough power to move. A boat that cannot move cannot be stolen."],
        ["5. Sail it out", "Drive it to any extraction buoy and complete an extraction like any other boat."],
        ["6. It is yours", "The boat and everything in its hold move to the captors' hangar. If the crew's berths are full, it is sold for parts."],
    ], [1.3, 4.2]))
    st.append(H2("Two boats, one crew"))
    st.append(P("A crew may split to bring out both their own boat and the prize. Two players in a Tier 2 can take a Tier 3, then one sails each home. "
                "Both are short-handed on the way out, which is exactly when other crews will be hunting."))
    st.append(H2("Counterplay for the owners"))
    st += B([
        "<b>Retake it.</b> Any owner still alive outside the hull can board their own boat by the same methods.",
        "<b>Hot hull.</b> A stolen boat sends an automatic distress tone every 30 seconds until it is extracted. Every crew sees its bearing, so the thief is hunted.",
        "<b>Leave it worthless.</b> Owners can shoot out their own consoles as they retreat, raising the repair work the thieves must do under pressure.",
    ])
    st.append(H2("Fairness rules"))
    st += B([
        "The free loaner boat is never worth stealing: it converts to scrap.",
        "A stolen boat arrives with all the damage it took, and cannot be insured for its first two raids.",
        "Losing a boat never ends a player's session. The loaner is always available, and insurance softens the loss (section 13).",
    ])

    # 12 -----------------------------------------------------------
    st += H1("12. Extraction", "Getting out")
    st += B([
        "Dock the boat at an extraction buoy and trigger the signal. The lift takes about 20 seconds to arrive.",
        "The signal is one of the loudest sounds in the game. Every crew learns that someone is leaving, and from where.",
        "Everyone aboard the boat when the lift completes is extracted. Anyone still outside is left behind.",
        "Crews that expect a fight at the buoy can send a diver ahead to check it, or wait for another crew to trigger it first.",
    ])
    st.append(H2("What you keep"))
    st.append(table([
        ["Outcome", "Your boat", "Cargo in the hold", "Gear you carried"],
        ["Extract in your own boat", "Kept", "Kept", "Kept"],
        ["Extract in a stolen boat, yours left behind", "Yours lost; the stolen boat kept", "The stolen hold is kept", "Kept"],
        ["You die, your crew extracts", "Kept", "Kept", "Lost, unless a crewmate brought your body aboard"],
        ["Whole crew dies or the boat sinks", "Lost (insurance pays out after three hours)", "Lost", "Lost, except the secure case"],
        ["Still in the trench when the surge hits", "Lost (insurance pays out after three hours)", "Lost", "Lost, except the secure case"],
    ], [1.9, 1.3, 1.1, 1.5]))

    # 13 -----------------------------------------------------------
    st += H1("13. Loot, economy and insurance", "Meta game")
    st.append(H2("Loot types"))
    st.append(table([
        ["Type", "Examples", "Used for"],
        ["Scrap and parts", "Plating, pumps, cable, fuel cells", "Repairs and upgrade recipes; bulky and low value each"],
        ["Valuables", "Bullion, sealed cases, artwork", "Selling to the Fence for credits"],
        ["Tech", "Sonar boards, drive coils, prototype modules", "Unlocking and building boat upgrades"],
        ["Intel", "Keycards, site charts, door codes", "Opening the best rooms in a later raid"],
        ["Trophies", "Parts taken from large wildlife", "High-value trades and cosmetics"],
        ["Ordnance", "Torpedoes, decoys, breach pod cutters", "Restocking without paying the Shipwright"],
    ], [1.0, 2.0, 2.5]))
    st.append(H2("Inventory"))
    st += B([
        "<b>Grid storage everywhere.</b> Items take up cells by size. The suit pack, the boat's hold and the stash are all grids.",
        "<b>The hold is the real backpack.</b> A Tier 1 hold is 6 by 6 cells; a Tier 3 vault is several times larger.",
        "<b>Secure case.</b> A very small personal container that survives death. It holds keys and small valuables, not weapons.",
        "<b>Large items</b> cannot go in a pack. They are winched or carried in two hands, so stealing them takes a plan.",
    ])
    st.append(H2("Credits: where they come from and go"))
    st.append(table([
        ["Income", "Costs"],
        ["Selling loot and trophies", "Hull and system repairs after every raid"],
        ["Contract rewards", "Torpedoes, decoys, breach pods, consumables"],
        ["Selling captured boats", "Upgrades and their parts"],
        ["Insurance payouts", "Insurance premiums, stash and hangar expansion"],
    ], [2.75, 2.75], bold_first=False))
    st.append(H2("Insurance"))
    st += B([
        "<b>Premium before every dive.</b> Insuring a hull is a choice made, and paid for, each time it launches.",
        "<b>Three-hour recovery timer.</b> If an insured boat is lost, nothing comes back at once. The claim sits on a three-hour real-time timer, which keeps running while the player is offline.",
        "<b>What comes back.</b> When the timer ends the owner collects a replacement hull of the same class, or its value in credits. The owner chooses which when collecting. Installed upgrades are only partly covered.",
        "<b>Any insured loss counts:</b> sunk, stolen, or left in the trench at the surge.",
        "<b>Meanwhile, the loaner.</b> The free Tier 1 Sardine is always available, so the wait is spent back in the trench rebuilding, not locked out.",
        "<b>Gear insurance:</b> insured items that nobody extracts with are returned on the same timer. If someone else takes them out, they are gone.",
        "<b>Not insurable:</b> cargo, and a stolen boat during its first two raids.",
    ])
    st.append(callout("Managing gear fear",
                      "Losing a boat has to hurt, or stealing one means nothing. It must not hurt so much that players stop launching. "
                      "The three-hour timer keeps the loss severe while guaranteeing that something comes back, and the loaner gives the player a reason to keep playing during the wait. "
                      "This balance is still the biggest design risk in the game (section 23).", AMBER))

    # 14 -----------------------------------------------------------
    st += H1("14. Submarine classes and upgrades", "The fleet")
    st.append(table([
        ["", "Tier 1: Sardine", "Tier 2: Mako", "Tier 3: Leviathan"],
        ["Role", "Starter and loaner", "Strike boat", "Salvage cruiser"],
        ["Crew", "1 to 2", "2 to 3", "3 to 4"],
        ["Hold", "6 by 6 grid", "Medium bay", "Large vault"],
        ["Drive", "Loud diesel-electric", "Fast, with a silent electric mode", "Slow, heavy, quiet for its size"],
        ["Depth rating", "Shelf", "Slope (floor with upgrade)", "Floor"],
        ["Torpedo tubes", "None", "2", "4"],
        ["Breach pods", "None; boards by swimming", "1", "2"],
        ["Extras", "Small and hard to hear when stopped", "Best speed in the trench", "Dual airlocks, decoy launchers, deck turret"],
        ["Hull plating", "Thin: 8 s to cut", "Medium: 15 s to cut", "Reinforced: 25 s to cut"],
        ["Weakness", "Unarmed; shallow only", "Small hold; fragile if caught", "Loud at speed; needs a full crew"],
    ], [0.95, 1.5, 1.5, 1.55]))
    st.append(P("The classes are deliberately lopsided. A Sardine cannot fight a Leviathan, but it can hide from one, follow it to a wreck, and board it while half its crew is outside."))
    st.append(H2("Upgrades installed in the workshop"))
    st.append(table([
        ["Upgrade line", "Effect", "Trade-off"],
        ["Propellers", "Quieter at every speed", "Slightly lower top speed"],
        ["Hull plating", "Longer cutting time for boarders; deeper rating", "Heavier: slower to turn"],
        ["Sonar suite", "Longer ping range, faster classification, narrower passive bearing", "Draws more power"],
        ["Bilge pumps", "Clears flood water faster", "Louder while running"],
        ["Battery bank", "Longer on silent electric drive", "Takes hold space"],
        ["Storage racks", "More hold cells", "More weight when full"],
        ["Weapons bay", "Extra tube, faster reload, decoy launcher", "Costly ammunition"],
        ["Dive bay", "Faster winch, second airlock, pod guidance range", "None; purely expensive"],
        ["Security", "Slower helm override, internal door locks, cameras", "None; purely expensive"],
    ], [1.2, 2.6, 1.7]))
    st.append(P("Each line has three levels. Upgrades are built from Tech loot plus credits, so the best boats come from raiding, not from grinding currency. "
                "Boats can also be named and painted; cosmetics never affect noise or toughness."))

    # 15 -----------------------------------------------------------
    st += H1("15. Progression", "Long-term goals")
    st += B([
        "<b>The hangar is the main progression.</b> More berths, better boats, deeper upgrade lines.",
        "<b>Trader reputation</b> unlocks stock: suits, weapons, upgrade blueprints and insurance terms.",
        "<b>Contracts</b> give direction each session and teach each site.",
        "<b>Charts and keys</b> are knowledge you earn: a chart of the biolab's vault is worth more than a gun.",
        "<b>Captain's log</b> records raids, boats taken and boats lost. It is the bragging board.",
        "<b>No character levels that add damage or health.</b> A new player in the same boat is as dangerous as a veteran; the veteran simply knows more.",
        "<b>No pay-to-win.</b> Anything sold for real money would be cosmetic only. See open decisions for the business model.",
    ])

    # 16 -----------------------------------------------------------
    st += H1("16. Crew roles and co-op", "Playing together")
    st.append(table([
        ["Role", "Stands at", "Typical jobs"],
        ["Captain / helm", "Helm", "Route, speed, depth, when to run silent, when to leave"],
        ["Sonar and weapons", "Sonar and weapons consoles", "Listening, classifying, pinging, torpedoes, decoys"],
        ["Engineer", "Engineering, then wherever the leak is", "Power, pumps, welding breaches, repairs"],
        ["Diver / boarder", "Dive bay, then outside", "Wreck raids, hauling, breach pod assaults, repelling boarders"],
    ], [1.2, 1.7, 2.6]))
    st.append(P("Roles are habits, not locks. Anyone can do any job, and a good crew swaps as the situation changes."))
    st.append(H2("Playing with friends (release 1)"))
    st.append(P("The first release is co-op: one crew of friends against the trench. These rules are agreed."))
    st.append(table([
        ["Topic", "Rule"],
        ["Inviting", "The host opens a crew room in the drydock and invites up to three friends through Steam. Friends appear on the platform in person."],
        ["Hosting", "One player's computer runs the raid. Nobody needs an account beyond Steam, and there is no subscription or paid server."],
        ["Whose boat", "The crew launches in one member's boat. That player is the owner and bears the loss if it does not come back."],
        ["Cargo", "Money from sold cargo is split equally between everyone who extracts. Items a player carries on their person are theirs."],
        ["Captured boats", "A stolen boat goes to whoever holds its helm at extraction. If the crew sells it instead, the money is split equally."],
        ["Progress", "Each player keeps their own hangar, stash and trader reputation. Contract progress in a raid counts for the whole crew."],
        ["Falling in battle", "Downed players can be revived. A dead crewmate whose body is carried back to the boat can be brought back once per raid at the med station. Otherwise they watch through crewmates' helmet cameras."],
        ["Friendly fire", "Off."],
        ["Disconnects", "A player who drops can rejoin the same raid. If the host drops, the raid ends and everyone keeps what they brought in."],
    ], [1.1, 4.4]))
    st.append(H2("Solo and small crews"))
    st += B([
        "Small boats merge stations onto fewer consoles, so one or two players can run a Sardine without sprinting between rooms.",
        "A solo player cannot dive and crew the boat at once. Leaving it empty at a wreck is the solo risk, and the Sardine's quietness is the compensation.",
        "In release 1 the opposition scales to crew size (section 17). In release 2, separate solo and duo queues keep small crews from being matched against full Leviathans, if the player population allows it.",
        "Optional later feature: a hired AI deckhand who can hold the helm in place and weld breaches, but cannot fight or navigate.",
    ])

    # 17 (AI crews) ------------------------------------------------
    st += H1("17. AI crews", "The opposition in release 1")
    st.append(P("In the first release every other boat in the trench is run by the computer. AI crews follow the same rules as players: "
                "they make noise and hear it, their boats have hulls, compartments and cargo, and there are crew members inside who can be fought."))
    st.append(table([
        ["Crew type", "Boat", "Behaviour", "As a target"],
        ["Scavengers", "Sardine class", "Work the minor sites and wrecks. Timid: they run when threatened and call for help.", "The easy first boat to steal; little cargo"],
        ["Privateers", "Mako class", "Hunt by sound. They torpedo to cripple, then send a breach pod to board you.", "The main threat, and the mid-game prize"],
        ["Wardens", "Leviathan class", "Guard the richest site. Slow, heavily armed, with a full crew inside.", "The boss fight and the top prize"],
    ], [0.9, 0.9, 2.3, 1.4]))
    st.append(H2("How they behave at sea"))
    st += B([
        "They patrol, raid wrecks, investigate noise, hunt and flee, the same states as the rival in the current prototype.",
        "They ping on their own schedule, which gives careful players a free look at where they are.",
        "Scavengers and privateers are hostile to each other, so players can start a fight between them and pick over the result.",
        "A crippled crew may abandon ship. A boat left adrift is a prize with nobody guarding it, or bait.",
    ])
    st.append(H2("Inside an AI boat"))
    st += B([
        "AI crew members stand at stations. When boarded, they take cover, seal doors, try to repair the breach and fight.",
        "Crew counts follow the class: two on a Sardine, three on a Mako, four or more on a Leviathan.",
        "Their boats are stolen by the same six steps players use on each other (section 11).",
    ])
    st.append(H2("When they board you"))
    st += B([
        "A privateer pod clamps to the hull and the damage panel shows which compartment it is cutting into.",
        "The crew has those seconds to arm, seal doors or recall divers.",
        "If the boarders take the helm, they sail the boat away. Players still alive can retake it before it leaves the trench.",
    ])
    st.append(H2("Scaling to the crew"))
    st.append(table([
        ["Players", "AI boats in the trench", "Privateer boarding party", "Loot in wrecks"],
        ["1", "2", "1", "Base"],
        ["2", "3", "2", "About 1.5 times base"],
        ["3", "4", "2", "About 2 times base"],
        ["4", "5", "3", "About 2.5 times base"],
    ], [0.8, 1.5, 1.6, 1.6]))
    st.append(P("Three difficulty settings (calm, standard, hostile) adjust how well AI crews hear, how accurately they shoot and how many there are. Rewards rise with difficulty."))

    # 18 (was 17) --------------------------------------------------
    st += H1("18. Leviathans and other threats", "The trench itself")
    st.append(table([
        ["Threat", "Behaviour", "How crews deal with it"],
        ["Leviathan", "A creature larger than a Tier 3 boat. Drawn to sustained loud noise. Rams hulls and can crush a small boat.",
         "Go quiet and let it pass; lure it onto a rival with a decoy; drive it off with torpedoes. Killing one is rare and yields trophies."],
        ["AI crews", "Computer-run boats with crews inside; see section 17.",
         "Avoid, rob, or board them."],
        ["Mines", "Left over around the military wreck; also laid by players.", "Shown by a ping; avoided or detonated at range."],
        ["Pressure and heat", "Depth below rating; vent fields.", "Hull and suit upgrades; staying out."],
    ], [1.0, 2.3, 2.2]))

    # 18 -----------------------------------------------------------
    st += H1("19. Look, sound and interface", "Presentation")
    st.append(H2("Look"))
    st += B([
        "Interiors are worn industrial steel lit by practical lamps and console glow. Colour carries meaning: white for normal, red for silent, amber and strobe for damage.",
        "Outside is black water with particles in the floodlights and shapes at the edge of visibility.",
        "Suits and helmets cover faces. This fits the setting and keeps character art affordable.",
    ])
    st.append(H2("Sound"))
    st += B([
        "Sound is a game system, not decoration. Players learn to recognise a ping, a torpedo, a cutter on the hull, a pump, footsteps on the deck above.",
        "Voice chat is positional inside a boat and carried by radio between boat and divers. Radio can be heard as a faint signal by a nearby rival sonar operator.",
    ])
    st.append(H2("Interface"))
    st += B([
        "Almost everything is on in-world screens: the sonar scope, the damage panel, the cargo manifest.",
        "On-screen overlays are limited to health, air, a short prompt for the thing you are looking at, and the raid clock.",
"The decibel meter and directional vibration indicators (section 6) put the game's sound cues on screen for players who are hard of hearing or playing somewhere noisy.",
        "Full keyboard and mouse and gamepad support; text and colour choices that work for colour-blind players.",
    ])

    # 19 -----------------------------------------------------------
    st.append(H2("Visual targets"))
    st.append(P("These concept images set the art direction: gritty, industrial and oppressive. They are targets for modelling and lighting, not screenshots of the game."))
    st.append(target("target_helm.jpg", "The helm: windshield and instrument cluster", [
        "A framed windshield over a dash of analog gauges, a round sonar scope and small screens, all in one view.",
        "Headlight beams cut a short way into the water and catch drifting particles and rock.",
        "Worn, labelled, repaired equipment; nothing clean or new.",
    ]))
    st.append(target("target_dive_suit.jpg", "The heavy dive suit", [
        "Bulky, worn industrial steel. The face is always hidden behind an armoured helmet.",
        "Characters are defined by their gear and their vulnerability, not by features.",
        "Shoulder-mounted floodlights are the diver's only light outside the boat.",
    ]))
    st.append(target("target_dive_bay.jpg", "The dive bay and moon pool", [
        "The hub for hauling loot and launching breach pods.",
        "Practical, dim lighting against the dark, reflective surface of the pool.",
        "Metal grating, exposed piping and a heavy winch dominate the room.",
    ]))
    st.append(target("target_buoy.jpg", "The extraction buoy", [
        "A heavily mechanical structure with a bright, pulsing light.",
        "The light cuts through marine snow and silt: a way out, and a signal to every other crew.",
    ]))
    st.append(target("target_vault_door.jpg", "The biolab vault door", [
        "High-value wrecks must look different from player boats.",
        "Heavy pressure doors, barnacles and glowing growth.",
        "Active hazards in view, such as a patrolling security drone.",
    ]))
    st.append(target("target_leviathan.jpg", "The leviathan", [
        "Rarely seen in full. A massive silhouette at the edge of the floodlights.",
        "Scale and dread come from how it dwarfs the boat, not from detail.",
    ]))
    st.append(H3("How close each target can be built"))
    st.append(table([
        ["Target", "Buildable now in code", "Needs made or bought art"],
        ["Helm", "Windshield, dash layout, working gauges and scope, headlight beams, particles, rock", "First-person hands on the controls; fine gauge detail"],
        ["Dive suit", "Helmet lights and their beams", "The suit itself: a detailed, rigged character model"],
        ["Dive bay", "Room layout, grating, lamps, red strips, signage, the pool surface, a blocky winch", "A detailed winch, lockers, hanging suits and clutter"],
        ["Buoy", "Structure from simple shapes, pulsing light, cables, silt and particles", "A detailed model with wear"],
        ["Vault door", "A door from simple shapes with hazard markings; a basic drone", "Barnacles, growth, glowing flora, a detailed drone"],
        ["Leviathan", "Movement, silhouette at the light's edge, glow", "The creature model and its animation; the least detail needed of all six"],
    ], [0.8, 2.5, 2.2]))

    st += H1("20. Game modes", "Ways to play")
    st.append(table([
        ["Mode", "Description", "Purpose"],
        ["Co-op raids (release 1)", "You and up to three friends in one boat against the trench: wrecks, wildlife and AI crews whose boats can be boarded and stolen, and who can board yours.",
         "The first release. Hosted by a player and joined by invite; no paid servers."],
        ["Contested raids (release 2)", "Four to six player crews in one trench, plus everything in co-op raids.", "Added once co-op is solid. Needs dedicated servers and anti-cheat."],
        ["Shakedown", "A practice dive in a loaner with nothing at stake.", "Learning the stations and the sonar."],
    ], [1.2, 2.8, 1.5]))

    # 20 -----------------------------------------------------------
    st += H1("21. What it takes to build", "Technical and production")
    st.append(H2("Technology"))
    st += B([
        "<b>Engine:</b> Godot 4, as used by the prototype. It handles the lighting, fog and reflections this look depends on.",
        "<b>Boats as rooms:</b> each submarine interior is simulated as its own stationary space, while the ocean tracks where the boats are. "
        "This avoids the hardest problem in vehicle games, players walking around inside a fast-moving object, and is how the prototype already works. "
        "The view through the windshield is the ocean drawn around that room. The prototype now draws rock, the buoy and stand-in wrecks outside the glass, all at one depth.",
        "<b>Networking for co-op:</b> one player's computer hosts the raid and friends join by Steam invite. The host's game decides what happens, which is fine among friends and needs no paid servers.",
        "<b>Networking for contested play:</b> dedicated servers that decide every outcome, so players cannot cheat by editing their own game.",
        "<b>Built in from the start:</b> multiplayer is the next thing added to the prototype, before more features. Every later feature has to work for several players, and adding that afterwards would mean rebuilding them.",
        "<b>Online services:</b> release 1 needs only Steam, for invites and saves. Release 2 adds a database for every player's hangar and stash, matchmaking and anti-cheat.",
    ])
    st.append(H2("Content"))
    st += B([
        "Three submarine interiors, three major sites, minor sites, and the drydock.",
        "Divers and suits, a leviathan and smaller wildlife, drones and AI crews, each needing models and animation.",
        "About ten weapons and tools, each with models, animation and sound.",
        "A full sound set, which carries more of the experience here than in most games.",
    ])
    st.append(callout("What a solo developer with AI help can and cannot cover",
                      "Game logic, systems, interfaces, lighting and environments built from purchased or free asset packs are within reach, and the prototype shows that. "
                      "Original characters, creatures, weapons and animation need artists or bought assets. "
                      "Contested online play needs paid servers, security work, and enough players online at once to fill raids. "
                      "That last point is a marketing and community problem, not a programming one, and it is why the plan below reaches co-op first.", AMBER))

    st.append(H2("Build plan"))
    st.append(table([
        ["Milestone", "Goal", "Main features", "Done when"],
        ["M0. Solo slice", "Prove the sonar and the boat", "One interior, sonar helm, one rival, torpedoes, breaches, dock and salvage loop",
         "<b>Built.</b> Automated tests pass; not yet played by a person."],
        ["M1. Co-op foundation", "Friends in one boat", "Host and join, crewmates visible to each other, shared helm and stations, breaches and salvage in sync",
         "<b>Built.</b> An automated three-player run passes; not yet played by people."],
        ["M2. Outside the hull", "Diving and wrecks", "Suits, air, swimming, one full wreck site, loot containers, on-foot weapons, AI defenders, downed and revive",
         "A crew raids a wreck on foot and hauls the loot home."],
        ["M3. AI crews and boarding", "The signature feature", "AI boats with crews inside, player torpedoes and tether, breach pods, stealing a boat, AI crews boarding the players",
         "A crew steals an AI boat and extracts it, and can lose theirs the same way."],
        ["M4. Drydock and economy", "A reason to come back", "Hangar, stash, grid inventory, traders, contracts, three boat classes, upgrades, insurance",
         "Players finish ten raids and want an eleventh."],
        ["M5. Content and polish", "Ready to sell", "Three major sites, depth bands, leviathan, events, final sound, tutorial, settings, Steam invites and saves",
         "<b>Release 1:</b> co-op on Steam."],
        ["R2. Contested raids", "Crews against crews", "Dedicated servers, matchmaking, anti-cheat, hot-hull rule, queues by crew size",
         "<b>Release 2.</b> Raids fill reliably in a public test."],
        ["Live", "Keep it alive", "New sites, boats, contracts, balance", "Ongoing."],
    ], [1.0, 1.05, 2.2, 1.25]))
    st.append(P("Every milestone leaves a playable game. M1 to M5 need no paid servers. The plan gives no dates: "
                "the pace depends on art, budget and how much playtesting each milestone gets."))

    # 22 (feature list) --------------------------------------------
    st += H1("22. Feature list and current status", "Checklist")
    st.append(P("Every feature in this document, with the milestone it belongs to and whether it exists today."))
    rows = [["Feature", "Milestone", "Status today"]]
    feats = [
        ("Walkable submarine interior (control room, passage, dive bay)", "M0", "Built"),
        ("Helm: engine orders, rudder, docking", "M0", "Built"),
        ("Active and passive sonar on an in-world screen", "M0", "Built"),
        ("Decibel meter on the helm and engineering consoles", "M1", "Built on the helm (analog dial); not on engineering"),
        ("Directional vibration indicators", "M1", "Not built"),
        ("Helm windshield in the same view as the instruments", "M2", "Built, first pass"),
        ("Controllable headlights", "M2", "Built; they switch off in silent running and can be seen"),
        ("Noise model and silent running with red lighting", "M0", "Built"),
        ("One rival boat: patrol, investigate, hunt", "M0", "Built (AI)"),
        ("Torpedoes that home on noise", "M0", "Built (rival only)"),
        ("Hull breaches, flooding, welding repairs", "M0", "Built"),
        ("Dock, winch crates aboard, bank at the buoy", "M0", "Built"),
        ("Sinking and respawn", "M0", "Built"),
        ("Host and join a raid with friends", "M1", "Built: join by address; Steam invites not yet"),
        ("Crewmates visible and animated inside the boat", "M1", "Built, with placeholder characters"),
        ("Shared stations kept in sync for every player", "M1", "Built"),
        ("Leaving the hull: suits, air, swimming", "M2", "Not built"),
        ("Wreck interiors with loot containers and hazards", "M2", "Not built"),
        ("On-foot weapons and tools", "M2", "Not built"),
        ("AI divers, drones, wildlife", "M2", "Not built"),
        ("Downed state and revive", "M2", "Not built"),
        ("AI crews with boats: scavengers, privateers, wardens", "M3", "Not built"),
        ("Player torpedoes, decoys, tether", "M3", "Not built"),
        ("Breach pods", "M3", "Not built"),
        ("Boarding by swimming over and cutting in", "M3", "Not built"),
        ("Stealing a boat: lock override, repair, sail out", "M3", "Not built"),
        ("AI crews boarding the players' boat", "M3", "Not built"),
        ("Compartment and system damage, power routing", "M3", "Not built"),
        ("Drydock, hangar, stash, loadouts", "M4", "Not built"),
        ("Grid inventory and secure case", "M4", "Not built"),
        ("Traders, contracts, reputation", "M4", "Not built"),
        ("Three boat classes and upgrade lines", "M4", "Not built"),
        ("Insurance with the three-hour recovery timer; the loaner", "M4", "Not built"),
        ("Depth, ballast and depth bands", "M5", "Not built"),
        ("Diesel and electric drive with battery", "M5", "Not built"),
        ("Three major sites; raid clock and events", "M5", "One placeholder site list only"),
        ("Leviathan", "M5", "Not built"),
        ("Difficulty settings and scaling to crew size", "M5", "Not built"),
        ("Save data, settings, tutorial", "M5", "Basic save only"),
        ("Final sound and music", "M5", "Placeholder, untested by ear"),
        ("Sound captions", "M5", "Not built"),
        ("Steam invites and cloud saves", "M5", "Not built"),
        ("Player crews against player crews", "R2", "Not built"),
        ("Dedicated servers, matchmaking, anti-cheat", "R2", "Not built"),
        ("Hot-hull rule and queues by crew size", "R2", "Not built"),
        ("New sites, boats, cosmetics", "Live", "Not built"),
    ]
    for f in feats:
        rows.append(list(f))
    t = table(rows, [3.3, 0.9, 1.3], bold_first=False)
    st.append(t)

    # 22 -----------------------------------------------------------
    st.append(PageBreak())
    st += H1("23. Risks and open decisions", "For you to decide")
    st.append(P("This document describes the intended game. Rules marked proposed, and every number, are starting points to be changed by playtesting. "
                "The risks and decisions below are the ones that most affect what gets built."))
    st.append(H2("Main risks"))
    st.append(table([
        ["Risk", "Why it matters", "How the design answers it"],
        ["Keeping co-op in sync", "Every feature must behave the same for each player. Bugs here feel worse than missing features.",
         "Built first (M1) and checked with automated multi-player test runs."],
        ["Gear fear", "Losing a boat that took days to build can make players quit.", "Loaner, cheap Tier 1 boats, partial insurance; tuned in playtests."],
        ["AI that is fun to fight", "Release 1 depends on computer-run crews feeling like real opponents, at sea and inside a hull.", "They use the same rules as players; three types with clear habits; difficulty settings."],
        ["Waiting in the dark", "Slow travel with nothing happening is dull.", "A compact trench, minor sites on every route, events, sound that always tells a story."],
        ["Art cost", "Characters, creatures and weapons cannot be generated in code.", "Suits hide faces; darkness hides distance; budget for asset packs or an artist."],
        ["Too few players online (release 2)", "A contested raid needs four to six crews at once. Extraction games die when queues are empty.",
         "Release 1 needs only you and your friends, and builds the audience first."],
        ["Snowballing (release 2)", "Strong crews take the best boats and become stronger.", "Lopsided classes, hot-hull rule, stolen boats arrive damaged, separate queues."],
        ["Insurance side effects", "In co-op, saves live on the player's own computer, so the clock can be changed to skip the three-hour wait. In release 2, a stolen boat that is also replaced by insurance adds a boat to the economy every time.",
         "Accept clock-skipping among friends; enforce the timer on servers in release 2. Replacement hulls come without full upgrades; revisit prices before release 2."],
        ["The name", "Hulljack has only had a web search. It has not been checked against trademarks or the Steam store.",
         "Check Steam, the trademark register and the web address before any public page."],
    ], [1.2, 2.1, 2.2]))
    st.append(H2("Decisions"))
    st.append(table([
        ["Decision", "Position", "Status"],
        ["Release order", "Co-op against AI crews first, then crews against crews", "<b>Decided</b>"],
        ["Name", "Hulljack", "<b>Chosen</b>; legal check to do"],
        ["Co-op money and boats", "Cargo money split equally; a stolen boat goes to whoever holds its helm at extraction (section 16)", "<b>Decided</b>"],
        ["Bringing back the dead", "Once per raid at the med station, co-op only", "<b>Decided</b>"],
        ["Business model", "One-time purchase, no pay-to-win", "Recommended; open"],
        ["Early access", "Sell from M4 while M5 content is added, or wait for the full release 1", "Open"],
        ["Scuttling", "Owners may not destroy their own boat to deny it", "Recommended; open"],
        ["Wipes (release 2)", "Seasonal resets of hangars, or permanent progress", "Open; decide before release 2"],
        ["Player crews per raid (release 2)", "Start at four and raise it if raids feel empty", "Recommended; open"],
        ["Art budget", "Bought asset packs up to M4; revisit before release", "Recommended; open"],
        ["Insurance recovery", "Premium each dive; a three-hour real-time timer before anything comes back", "<b>Decided</b>"],
        ["What insurance returns", "Replacement hull or its value in credits, owner's choice; upgrades partly covered", "<b>Decided</b>"],
        ["Helm view", "Windshield and instruments in one field of view; controllable headlights", "<b>Decided</b>"],
        ["Headlights can be seen", "Visible to others at close range; off automatically in silent running", "<b>Decided</b>"],
        ["Accessibility", "Decibel meter and directional vibration indicators for every player", "<b>Decided</b>"],
        ["Sound captions", "Switchable on-screen labels for important sounds", "<b>Decided</b>"],
    ], [1.35, 2.6, 1.55]))

    doc = Doc(OUT)
    doc.multiBuild(st)
    print("wrote", OUT, os.path.getsize(OUT) // 1024, "KB")


if __name__ == "__main__":
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    build()
