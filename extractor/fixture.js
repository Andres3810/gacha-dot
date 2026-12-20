// Original geometric fixture written by FFDec, not by a hand-coded SWF serializer.
function type(n) { return Java.type('com.jpexs.decompiler.flash.' + n); }
var swf = new (type('SWF'))();
function tag(n) { return new (type('tags.' + n + 'Tag'))(swf); }
function struct(n) { return new (type('types.' + n))(); }
swf.version = 11; swf.frameRate = 12; swf.frameCount = 1; swf.hasEndTag = true;
swf.displayRect = new (type('types.RECT'))(-1000, 1000, -1000, 1000);
var shape = tag('DefineShape'); shape.shapeId = 1;
shape.shapeBounds = new (type('types.RECT'))(-31, 49, 13, 73);
var fill = struct('FILLSTYLE'); fill.color = new (type('types.RGB'))(17, 99, 180);
shape.shapes.fillStyles.fillStyles = Java.to([fill], 'com.jpexs.decompiler.flash.types.FILLSTYLE[]');
var records = shape.shapes.shapeRecords; records.clear();
var move = struct('shaperecords.StyleChangeRecord'); move.stateMoveTo = true;
move.moveDeltaX = -31; move.moveDeltaY = 13; move.stateFillStyle1 = true; move.fillStyle1 = 1; records.add(move);
[[80,0],[0,60],[-80,0],[0,-60]].forEach(function(v) {
    var edge = struct('shaperecords.StraightEdgeRecord'); edge.generalLineFlag = true;
    edge.deltaX = v[0]; edge.deltaY = v[1]; records.add(edge);
});
records.add(struct('shaperecords.EndShapeRecord')); swf.addTag(shape);
function sprite(id, count) { var t = tag('DefineSprite'); t.spriteId = id; t.frameCount = count; t.hasEndTag = true; return t; }
function place(parent, id, depth, name, end, mat, kind) {
    var p = tag(kind || 'PlaceObject2'); p.placeFlagHasCharacter = true; p.characterId = id; p.depth = depth;
    if (name) { p.placeFlagHasName = true; p.name = name; }
    if (end) { p.placeFlagHasClipDepth = true; p.clipDepth = end; }
    if (mat) { p.placeFlagHasMatrix = true; p.matrix = mat; }
    parent.addTag(p); return p;
}
function remove(parent, d) { var p = tag('RemoveObject2'); p.depth = d; parent.addTag(p); }
var piece = sprite(2, 2); place(piece, 1, 5, 'Ink', 0, null); piece.addTag(tag('ShowFrame'));
remove(piece, 5); piece.addTag(tag('ShowFrame')); swf.addTag(piece);
var root = sprite(3, 4), mat = struct('MATRIX');
mat.hasScale = true; mat.scaleX = -1; mat.scaleY = 2; mat.hasRotate = true;
mat.rotateSkew0 = 0.5; mat.rotateSkew1 = -0.25; mat.translateX = 7; mat.translateY = -33;
place(root, 2, 8, 'Piece', 0, mat); place(root, 1, 7, null, 0, null);
place(root, 1, 4, 'Mask', 7, null); place(root, 1, 5, null, 0, null);
var lab = tag('FrameLabel'); lab.name = 'MiXeD'; root.addTag(lab); root.addTag(tag('ShowFrame'));
var update = tag('PlaceObject2'); update.placeFlagMove = true; update.depth = 8;
update.placeFlagHasColorTransform = true; update.colorTransform = struct('CXFORMWITHALPHA');
var c = update.colorTransform; c.hasMultTerms = c.hasAddTerms = true;
c.redMultTerm = 128; c.greenMultTerm = c.blueMultTerm = 256; c.alphaMultTerm = 64; c.redAddTerm = -9;
root.addTag(update); root.addTag(tag('ShowFrame'));
var replace = tag('PlaceObject2'); replace.placeFlagMove = true; replace.depth = 8;
replace.placeFlagHasCharacter = true; replace.characterId = 1;
replace.placeFlagHasName = true; replace.name = 'Other'; root.addTag(replace);
remove(root, 4); root.addTag(tag('ShowFrame'));
remove(root, 5); remove(root, 7); root.addTag(tag('ShowFrame')); swf.addTag(root);
var bitmap = tag('DefineBitsLossless'); bitmap.setCharacterId(4);
var pixel = new (Java.type('java.awt.image.BufferedImage'))(1, 1, 1);
var png = new (Java.type('java.io.ByteArrayOutputStream'))();
Java.type('javax.imageio.ImageIO').write(pixel, 'png', png); bitmap.setImage(png.toByteArray()); swf.addTag(bitmap);
var author = sprite(5, 9);
place(author, 1, 2, null, 0, null);
var hidden = place(author, 4, 1, null, 0, mat, 'PlaceObject3');
hidden.placeFlagHasImage = hidden.placeFlagHasVisible = hidden.placeFlagHasRatio = true;
hidden.setVisible(arguments[1] === 'invalid' ? 2 : 0); hidden.setRatio(0);
author.addTag(tag('ShowFrame')); author.addTag(tag('ShowFrame'));
function moveAuthor() {
    var p = tag('PlaceObject3'); p.placeFlagMove = true; p.depth = 1; author.addTag(p); return p;
}
var keep = moveAuthor(); keep.placeFlagHasRatio = true; keep.setRatio(65535); author.addTag(tag('ShowFrame'));
var show = moveAuthor(); show.placeFlagHasVisible = true; show.setVisible(1); author.addTag(tag('ShowFrame'));
var successor = moveAuthor(); successor.placeFlagHasCharacter = true; successor.characterId = 1; author.addTag(tag('ShowFrame'));
var explicit = moveAuthor(); explicit.placeFlagHasCharacter = true; explicit.characterId = 4;
explicit.placeFlagHasImage = explicit.placeFlagHasVisible = explicit.placeFlagHasRatio = true;
explicit.setVisible(0); explicit.setRatio(17); author.addTag(tag('ShowFrame'));
remove(author, 1); author.addTag(tag('ShowFrame'));
place(author, 4, 1, null, 0, null); author.addTag(tag('ShowFrame')); author.addTag(tag('ShowFrame')); swf.addTag(author);
var links = tag('SymbolClass'); links.tags.add(3); links.names.add('chara');
links.tags.add(5); links.names.add('AuthorState');
var padded = tag('DefineShape'); padded.shapeId = 7; padded.shapes = shape.shapes;
padded.shapeBounds = new (type('types.RECT'))(-51, 50, -7, 74); swf.addTag(padded);
var text = tag('DefineEditText'); text.setCharacterId(6); swf.addTag(text);
var leaves = sprite(8, 2); place(leaves, 2, 1); leaves.addTag(tag('ShowFrame'));
place(leaves, 4, 2); place(leaves, 6, 3); place(leaves, 7, 4); leaves.addTag(tag('ShowFrame')); swf.addTag(leaves);
links.tags.add(8); links.names.add('Leaves');
var wrapper = sprite(10, 1); place(wrapper, 7, 1); wrapper.addTag(tag('ShowFrame')); swf.addTag(wrapper);
var states = sprite(9, 7);
place(states, 1, 1); states.addTag(tag('ShowFrame'));
remove(states, 1); place(states, 10, 3); states.addTag(tag('ShowFrame'));
remove(states, 3); states.addTag(tag('ShowFrame'));
place(states, 1, 1); place(states, 1, 2); states.addTag(tag('ShowFrame'));
remove(states, 1); remove(states, 2); place(states, 6, 1); states.addTag(tag('ShowFrame'));
remove(states, 1); place(states, 2, 1); states.addTag(tag('ShowFrame')); states.addTag(tag('ShowFrame')); swf.addTag(states);
var extra = sprite(11, 2); place(extra, 4, 1); extra.addTag(tag('ShowFrame'));
remove(extra, 1); place(extra, 7, 1); extra.addTag(tag('ShowFrame')); swf.addTag(extra);
var unknown = sprite(12, 3); place(unknown, 1, 1); unknown.addTag(tag('ShowFrame'));
unknown.addTag(tag('SetBackgroundColor')); unknown.addTag(tag('ShowFrame')); unknown.addTag(tag('ShowFrame')); swf.addTag(unknown);
var transient = sprite(13, 1); place(transient, 6, 1); remove(transient, 1);
var invisible = place(transient, 4, 1, null, 0, null, 'PlaceObject3');
invisible.placeFlagHasVisible = true; invisible.setVisible(0); transient.addTag(tag('ShowFrame')); swf.addTag(transient);
links.tags.add(7); links.names.add('fixture.Ink42'); links.tags.add(4); links.names.add('fixture.Image7'); swf.addTag(links);
if (arguments[1] === 'bundle' || arguments[1] === 'bundle-all') {
    function bank(id, children, frames) {
        var bank = sprite(id, frames);
        children.forEach(function(child, index) { place(bank, child, index + 1); });
        for (var f = 0; f < frames; ++f) bank.addTag(tag('ShowFrame'));
        swf.addTag(bank);
    }
    var pattern = tag('DefineBitsLossless'); pattern.setCharacterId(14);
    pixel.setRGB(0, 0, 0x2468B0); png.reset(); Java.type('javax.imageio.ImageIO').write(pixel, 'png', png);
    pattern.setImage(png.toByteArray()); swf.addTag(pattern);
    var textured = tag('DefineShape'); textured.shapeId = 15; textured.shapeBounds = shape.shapeBounds;
    textured.shapes.shapeRecords = shape.shapes.shapeRecords;
    var style = struct('FILLSTYLE'); style.fillStyleType = 64; style.bitmapId = 14; style.bitmapMatrix = struct('MATRIX');
    style.bitmapMatrix.hasScale = true; style.bitmapMatrix.scaleX = style.bitmapMatrix.scaleY = 20;
    textured.shapes.fillStyles.fillStyles = Java.to([style], 'com.jpexs.decompiler.flash.types.FILLSTYLE[]');
    swf.addTag(textured);
    bank(24343, [2], 1); bank(24708, [4], 1); bank(25165, [10, 15], 1); bank(25649, [4], 1);
    [25541, 25837, 25905, 28001, 28303, 28343].forEach(function(id) { bank(id, [1], 1); });
    [24517, 25568, 25572, 25576, 25680, 25842, 28074, 28117, 28161, 28179, 28345, 28347,
     28413, 28456, 28460, 28645, 28654, 28671, 28729, 28734].forEach(function(id) { bank(id, [2, 6, 7], 1); });
    if (arguments[1] === 'bundle-all') {
        [29852,29867,29949,29976,29979,29984,30030,30115,30131,30133,30135,30137,30166,30183,30186]
            .forEach(function(id) { bank(id, [1, 4, 6, 15], 2); });
        [28919,29044,29082,29086,29089,29195,29279,29323,29327,29330]
            .forEach(function(id) { bank(id, [1, 4, 6, 15], 2); });
        [30065,30067,29280].forEach(function(id) {
            var leaf = tag('DefineShape'); leaf.shapeId = id; leaf.shapes = shape.shapes;
            leaf.shapeBounds = shape.shapeBounds; swf.addTag(leaf);
        });
        [31198,31214,31222,31285,31311,31332,31341,31374,31400,31407,31479,31481,31523,31524,2250,4272]
            .forEach(function(id) { bank(id, [1, 4, 6, 15], 2); });
        [30608, 30877, 30901, 30931].forEach(function(id) { bank(id, [4], 1); });
        bank(29255, [4, 6], 2);
        [29333,29338,29341,29358,29373,24461,29376,29393,29395,29407,29410,29428,29485,29488,
         29496,29524,29528,29540,29555,29582,29711,29723,29728,29731,29740,30879,30914,30944,
         30966,30969,30987,31005,31020,31042,31073,30591,31078,31081,31087,31088,31094,31137,
         31108,31145,31158].forEach(function(id) { bank(id, [4, 6], 1); });
        [28026,28027,28028,28033,28034,28035,28037,28038,28039,29342,29497,29510].forEach(function(id) {
            var leaf = tag('DefineShape'); leaf.shapeId = id; leaf.shapes = shape.shapes;
            leaf.shapeBounds = shape.shapeBounds; swf.addTag(leaf);
        });
        [28917, 29752, 29755, 29758, 29786, 30524].forEach(function(id) { bank(id, [4, 24426], 2); });
        [24492,29789,29813,29821,29823,29832,29838,29848,30200,30217,30220,30236,30239,
         30241,30261,30263,30267,30277,30328,30334,199,30511,30513,30522,30538,30542]
            .forEach(function(id) { bank(id, [4, 24426], 2); });
        var logo = tag('DefineShape'); logo.shapeId = 24426; logo.shapes = shape.shapes;
        logo.shapeBounds = shape.shapeBounds; swf.addTag(logo);
        [24516, 24518, 24520, 24468, 24528, 24531, 24534, 24551, 24553, 4281, 24496,
         28736, 28739, 28741, 28745, 28748, 28769, 24550, 28771, 28774].forEach(function(id) {
            bank(id, [1, 6, 7], 1);
        });
    }
    bank(25546, [4, 7], 2); bank(30525, [25546], 5); bank(30526, [30525], 1);
    var plate = tag('DefineShape'); plate.shapeId = 30335; plate.shapes = shape.shapes;
    plate.shapeBounds = shape.shapeBounds; swf.addTag(plate);
    [30190, 30226, 30232, 30214, 30207, 30249, 30258, 30348, 30355, 30358, 30364, 30384, 30372, 30482]
        .forEach(function(id) { bank(id, [1], 1); });
}
swf.addTag(tag('ShowFrame')); var stream = new (Java.type('java.io.FileOutputStream'))(arguments[0]);
try { swf.saveTo(stream); } finally { stream.close(); }
