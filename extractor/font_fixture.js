// Original synthetic typography fixture written by FFDec. No game glyphs, names or text.
function type(n) { return Java.type('com.jpexs.decompiler.flash.' + n); }
var List = Java.type('java.util.ArrayList'), Integer = Java.type('java.lang.Integer');
var swf = new (type('SWF'))();
function tag(n) { return new (type('tags.' + n + 'Tag'))(swf); }
function struct(n) { return new (type('types.' + n))(); }
function rect(x0, x1, y0, y1) { return new (type('types.RECT'))(x0, x1, y0, y1); }
swf.version = 11; swf.frameRate = 12; swf.frameCount = 1; swf.hasEndTag = true;
swf.displayRect = rect(0, 4000, 0, 4000);
// Closed polygon in font units; null is an empty glyph such as a space.
function glyph(points) {
    var shape = struct('SHAPE'), records = new List();
    shape.numFillBits = 1; shape.numLineBits = 0;
    if (points) {
        var move = struct('shaperecords.StyleChangeRecord');
        move.stateMoveTo = true; move.moveDeltaX = points[0][0]; move.moveDeltaY = points[0][1];
        move.stateFillStyle0 = true; move.fillStyle0 = 1; records.add(move);
        for (var i = 1; i <= points.length; ++i) {
            var a = points[i - 1], b = points[i % points.length], edge = struct('shaperecords.StraightEdgeRecord');
            edge.generalLineFlag = true; edge.deltaX = b[0] - a[0]; edge.deltaY = b[1] - a[1]; records.add(edge);
        }
    }
    records.add(struct('shaperecords.EndShapeRecord'));
    shape.shapeRecords = records;
    return shape;
}
function box(scale, width, height) { return glyph([[0, 0], [width * scale, 0], [width * scale, -height * scale], [0, -height * scale]]); }
function wedge(scale, width, height) { return glyph([[0, 0], [width * scale, 0], [width * scale / 2, -height * scale]]); }
// rows: [code, glyph shape, advance in 1024-em units]. scale is 20 for DefineFont3 and 1 for DefineFont2.
function font(kind, id, name, scale, layout, rows) {
    var t = tag(kind), shapes = new List(), codes = new List(), advances = new List(), bounds = new List();
    t.fontID = id; t.fontName = name; t.fontFlagsWideCodes = true; t.fontFlagsWideOffsets = true;
    t.languageCode = new (type('types.LANGCODE'))(1);
    rows.forEach(function(row) {
        codes.add(Integer.valueOf(row[0])); shapes.add(row[1]); advances.add(Integer.valueOf(row[2] * scale));
        bounds.add(rect(0, 0, 0, 0));
    });
    t.glyphShapeTable = shapes; t.codeTable = codes;
    t.fontFlagsHasLayout = layout;
    if (layout) {
        t.fontAscent = 800 * scale; t.fontDescent = 200 * scale; t.fontLeading = 30 * scale;
        t.fontAdvanceTable = advances; t.fontBoundsTable = bounds; t.fontKerningTable = new List();
    }
    swf.addTag(t);
    return t;
}
function fontName(id, name) {
    var t = tag('DefineFontName'); t.fontId = id; t.fontName = name; t.fontCopyright = 'Synthetic fixture'; swf.addTag(t);
}
var sans = font('DefineFont3', 1, 'Fixture Sans', 20, true, [
    [32, glyph(null), 300], [65, wedge(20, 600, 700), 640], [66, box(20, 500, 700), 560],
    [241, box(20, 420, 480), 470]]);
fontName(1, 'Fixture Sans');
var mono = font('DefineFont2', 2, 'Fixture Mono Bold Italic', 1, false, [[48, box(1, 500, 700), 600], [49, wedge(1, 500, 700), 600]]);
mono.fontFlagsBold = mono.fontFlagsItalic = true;
var compact = tag('DefineFont4'); compact.fontID = 3; compact.fontName = 'Fixture Compact'; swf.addTag(compact);
font('DefineFont3', 4, 'Fixture Empty', 20, false, []);
if (arguments[1] === 'overflow') {
    // One glyph in each of several large code blocks: the format 4 table of the exporter outgrows its 16-bit length.
    font('DefineFont3', 5, 'Fixture Wide', 20, true, [[65, wedge(20, 600, 700), 640], [0x4E00, box(20, 900, 800), 1000],
        [0xAC00, box(20, 900, 800), 1000], [0xE000, box(20, 300, 300), 400], [0xFF21, wedge(20, 900, 800), 1000]]);
    // More codes than a format 4 table with one entry per code can hold at all.
    var many = [], shared = box(20, 500, 700);
    for (var code = 0x100; code < 0x100 + 32768; ++code) many.push([code, shared, 600]);
    font('DefineFont3', 6, 'Fixture Huge', 20, false, many);
}
function record(id, height, glyphs) {
    var r = struct('TEXTRECORD'), entries = new List();
    r.styleFlagsHasFont = true; r.fontId = id; r.textHeight = height;
    glyphs.forEach(function(index) {
        var e = struct('GLYPHENTRY'); e.glyphIndex = index; e.glyphAdvance = 640; entries.add(e);
    });
    r.glyphEntries = entries;
    return r;
}
function staticText(kind, id, records) {
    var t = tag(kind), list = new List();
    records.forEach(function(r) { list.add(r); });
    t.characterID = id; t.textBounds = rect(0, 2000, 0, 600); t.textMatrix = struct('MATRIX'); t.textRecords = list;
    swf.addTag(t);
}
staticText('DefineText', 10, [record(1, 400, [1, 2])]);
staticText('DefineText2', 11, [record(1, 520, [3]), record(2, 300, [0, 1])]);
if (arguments[1] === 'texts') {
    var first = record(1, 440, [2]), second = record(1, 1, [1]);
    first.styleFlagsHasColor = first.styleFlagsHasXOffset = first.styleFlagsHasYOffset = true;
    first.xOffset = -40; first.yOffset = 260; first.textColorA = struct('RGBA');
    first.textColorA.red = 12; first.textColorA.green = 34; first.textColorA.blue = 56; first.textColorA.alpha = 78;
    first.glyphEntries.get(0).glyphAdvance = -20; second.styleFlagsHasFont = false;
    staticText('DefineText2', 20, [first, second]);
}
function editText(id, setup) {
    var t = tag('DefineEditText');
    t.characterID = id; t.bounds = rect(0, 2000, 0, 600); t.variableName = ''; setup(t); swf.addTag(t);
}
editText(12, function(t) { t.hasFont = true; t.fontId = 2; t.fontHeight = 480; });
editText(13, function(t) { t.hasFontClass = true; t.fontClass = 'fixture.Sans'; t.fontHeight = 360; });
editText(14, function(t) {});
if (arguments[1] === 'texts') editText(21, function(t) {
    t.hasFont = t.hasLayout = t.hasText = t.readOnly = t.wordWrap = t.multiline = true;
    t.fontId = 1; t.fontHeight = 460; t.align = 2; t.leftMargin = 40; t.rightMargin = 80;
    t.leading = -20; t.indent = 60; t.variableName = 'fixtureField'; t.initialText = 'AB';
});
if (arguments[1] === 'dangling') editText(15, function(t) { t.hasFont = true; t.fontId = 99; t.fontHeight = 400; });
var links = tag('SymbolClass'); links.tags.add(Integer.valueOf(1)); links.names.add('fixture.Sans'); swf.addTag(links);
swf.addTag(tag('ShowFrame'));
var stream = new (Java.type('java.io.FileOutputStream'))(arguments[0]);
try { swf.saveTo(stream); } finally { stream.close(); }
