#include "visualizeritem.h"

#include <QFontDatabase>
#include <QImage>
#include <QPainter>
#include <QQuickWindow>
#include <QSGGeometryNode>
#include <QSGSimpleTextureNode>
#include <QSGTexture>
#include <QSGVertexColorMaterial>

#include <algorithm>
#include <cmath>
#include <cstring>

namespace {
constexpr double kTwoPi = 6.28318530717958647692;
constexpr double kHalfPi = 1.57079632679489661923;

using Vertex = QSGGeometry::ColoredPoint2D;

struct Rgba {
    unsigned char r;
    unsigned char g;
    unsigned char b;
    unsigned char a;
};

// Qt SceneGraph QSGVertexColorMaterial expects premultiplied RGBA bytes.
inline Rgba premultiply(const QColor &c) {
    const int a = qBound(0, c.alpha(), 255);
    const int r = (qBound(0, c.red(), 255) * a + 127) / 255;
    const int g = (qBound(0, c.green(), 255) * a + 127) / 255;
    const int b = (qBound(0, c.blue(), 255) * a + 127) / 255;
    return Rgba{static_cast<unsigned char>(r), static_cast<unsigned char>(g),
                static_cast<unsigned char>(b), static_cast<unsigned char>(a)};
}

inline Rgba premultiplyWithAlpha(const QColor &c, qreal alphaScale) {
    const int a = qBound(0, static_cast<int>(c.alphaF() * qBound<qreal>(0.0, alphaScale, 1.0) * 255.0 + 0.5), 255);
    const int r = (qBound(0, c.red(), 255) * a + 127) / 255;
    const int g = (qBound(0, c.green(), 255) * a + 127) / 255;
    const int b = (qBound(0, c.blue(), 255) * a + 127) / 255;
    return Rgba{static_cast<unsigned char>(r), static_cast<unsigned char>(g),
                static_cast<unsigned char>(b), static_cast<unsigned char>(a)};
}

inline Vertex makeVert(float x, float y, Rgba c) {
    Vertex v;
    v.set(x, y, c.r, c.g, c.b, c.a);
    return v;
}

inline void pushTri(std::vector<Vertex> &out, float x0, float y0, Rgba c0,
                    float x1, float y1, Rgba c1, float x2, float y2, Rgba c2) {
    out.push_back(makeVert(x0, y0, c0));
    out.push_back(makeVert(x1, y1, c1));
    out.push_back(makeVert(x2, y2, c2));
}

inline void pushRect(std::vector<Vertex> &out, qreal x, qreal y, qreal w, qreal h, Rgba col) {
    if (w <= 0.0 || h <= 0.0 || col.a == 0)
        return;
    const float x0 = static_cast<float>(x);
    const float y0 = static_cast<float>(y);
    const float x1 = static_cast<float>(x + w);
    const float y1 = static_cast<float>(y + h);
    pushTri(out, x0, y0, col, x1, y0, col, x1, y1, col);
    pushTri(out, x0, y0, col, x1, y1, col, x0, y1, col);
}

inline void pushVGradRect(std::vector<Vertex> &out, qreal x, qreal y, qreal w, qreal h, Rgba topCol, Rgba botCol) {
    if (w <= 0.0 || h <= 0.0 || (topCol.a == 0 && botCol.a == 0))
        return;
    const float x0 = static_cast<float>(x);
    const float y0 = static_cast<float>(y);
    const float x1 = static_cast<float>(x + w);
    const float y1 = static_cast<float>(y + h);
    pushTri(out, x0, y0, topCol, x1, y0, topCol, x1, y1, botCol);
    pushTri(out, x0, y0, topCol, x1, y1, botCol, x0, y1, botCol);
}

inline void pushRoundedRect(std::vector<Vertex> &out, qreal x, qreal y, qreal w, qreal h, qreal radius, Rgba col) {
    if (w <= 0.0 || h <= 0.0 || col.a == 0)
        return;
    const qreal r = qMin(radius, qMin(w, h) * 0.5);
    if (r < 0.75) {
        pushRect(out, x, y, w, h, col);
        return;
    }
    // Center + side bands
    pushRect(out, x + r, y, w - 2.0 * r, h, col);
    pushRect(out, x, y + r, r, h - 2.0 * r, col);
    pushRect(out, x + w - r, y + r, r, h - 2.0 * r, col);
    // 4 smooth 3-segment corner fans
    constexpr int kSegs = 3;
    const qreal cx[4] = {x + r, x + w - r, x + w - r, x + r};
    const qreal cy[4] = {y + r, y + r, y + h - r, y + h - r};
    const double startA[4] = {kTwoPi * 0.5, kTwoPi * 0.75, 0.0, kTwoPi * 0.25};
    for (int corner = 0; corner < 4; ++corner) {
        const float ox = static_cast<float>(cx[corner]);
        const float oy = static_cast<float>(cy[corner]);
        for (int s = 0; s < kSegs; ++s) {
            const double a0 = startA[corner] + (kHalfPi * s) / kSegs;
            const double a1 = startA[corner] + (kHalfPi * (s + 1)) / kSegs;
            pushTri(out, ox, oy, col,
                    static_cast<float>(cx[corner] + std::cos(a0) * r),
                    static_cast<float>(cy[corner] + std::sin(a0) * r), col,
                    static_cast<float>(cx[corner] + std::cos(a1) * r),
                    static_cast<float>(cy[corner] + std::sin(a1) * r), col);
        }
    }
}

inline void pushVGradRoundedRect(std::vector<Vertex> &out, qreal x, qreal y, qreal w, qreal h, qreal radius,
                                 const QColor &topQ, const QColor &botQ) {
    if (w <= 0.0 || h <= 0.0)
        return;
    const qreal r = qMin(radius, qMin(w, h) * 0.5);
    const Rgba topCol = premultiply(topQ);
    const Rgba botCol = premultiply(botQ);
    if (r < 0.75) {
        pushVGradRect(out, x, y, w, h, topCol, botCol);
        return;
    }
    auto colAtY = [&](qreal py) -> Rgba {
        const qreal t = qBound<qreal>(0.0, (py - y) / h, 1.0);
        const QColor mix = QColor::fromRgbF(
            topQ.redF() + (botQ.redF() - topQ.redF()) * t,
            topQ.greenF() + (botQ.greenF() - topQ.greenF()) * t,
            topQ.blueF() + (botQ.blueF() - topQ.blueF()) * t,
            topQ.alphaF() + (botQ.alphaF() - topQ.alphaF()) * t);
        return premultiply(mix);
    };
    const Rgba midTop = colAtY(y + r);
    const Rgba midBot = colAtY(y + h - r);
    pushVGradRect(out, x + r, y, w - 2.0 * r, h, topCol, botCol);
    pushVGradRect(out, x, y + r, r, h - 2.0 * r, midTop, midBot);
    pushVGradRect(out, x + w - r, y + r, r, h - 2.0 * r, midTop, midBot);
    constexpr int kSegs = 3;
    const qreal cx[4] = {x + r, x + w - r, x + w - r, x + r};
    const qreal cy[4] = {y + r, y + r, y + h - r, y + h - r};
    const double startA[4] = {kTwoPi * 0.5, kTwoPi * 0.75, 0.0, kTwoPi * 0.25};
    for (int corner = 0; corner < 4; ++corner) {
        const float ox = static_cast<float>(cx[corner]);
        const float oy = static_cast<float>(cy[corner]);
        const Rgba oc = (corner < 2) ? midTop : midBot;
        for (int s = 0; s < kSegs; ++s) {
            const double a0 = startA[corner] + (kHalfPi * s) / kSegs;
            const double a1 = startA[corner] + (kHalfPi * (s + 1)) / kSegs;
            const qreal px0 = cx[corner] + std::cos(a0) * r;
            const qreal py0 = cy[corner] + std::sin(a0) * r;
            const qreal px1 = cx[corner] + std::cos(a1) * r;
            const qreal py1 = cy[corner] + std::sin(a1) * r;
            pushTri(out, ox, oy, oc,
                    static_cast<float>(px0), static_cast<float>(py0), colAtY(py0),
                    static_cast<float>(px1), static_cast<float>(py1), colAtY(py1));
        }
    }
}

inline void pushEllipse(std::vector<Vertex> &out, qreal cx, qreal cy, qreal rx, qreal ry, Rgba col, int segs = 14) {
    if (rx <= 0.0 || ry <= 0.0 || col.a == 0)
        return;
    const float fx = static_cast<float>(cx);
    const float fy = static_cast<float>(cy);
    for (int i = 0; i < segs; ++i) {
        const double a0 = (kTwoPi * i) / segs;
        const double a1 = (kTwoPi * (i + 1)) / segs;
        pushTri(out, fx, fy, col,
                static_cast<float>(cx + std::cos(a0) * rx), static_cast<float>(cy + std::sin(a0) * ry), col,
                static_cast<float>(cx + std::cos(a1) * rx), static_cast<float>(cy + std::sin(a1) * ry), col);
    }
}

inline void pushRadialGlow(std::vector<Vertex> &out, qreal cx, qreal cy, qreal rx, qreal ry,
                           const QColor &centerQ, int segs = 28) {
    if (rx <= 0.0 || ry <= 0.0 || centerQ.alpha() == 0)
        return;
    const Rgba cCenter = premultiply(centerQ);
    QColor midQ = centerQ;
    midQ.setAlphaF(centerQ.alphaF() * 0.38);
    const Rgba cMid = premultiply(midQ);
    const Rgba cEdge{0, 0, 0, 0};
    const float fx = static_cast<float>(cx);
    const float fy = static_cast<float>(cy);
    for (int i = 0; i < segs; ++i) {
        const double a0 = (kTwoPi * i) / segs;
        const double a1 = (kTwoPi * (i + 1)) / segs;
        const double ca0 = std::cos(a0), sa0 = std::sin(a0);
        const double ca1 = std::cos(a1), sa1 = std::sin(a1);
        const float mx0 = static_cast<float>(cx + ca0 * rx * 0.52);
        const float my0 = static_cast<float>(cy + sa0 * ry * 0.52);
        const float mx1 = static_cast<float>(cx + ca1 * rx * 0.52);
        const float my1 = static_cast<float>(cy + sa1 * ry * 0.52);
        const float ex0 = static_cast<float>(cx + ca0 * rx);
        const float ey0 = static_cast<float>(cy + sa0 * ry);
        const float ex1 = static_cast<float>(cx + ca1 * rx);
        const float ey1 = static_cast<float>(cy + sa1 * ry);
        // Inner core -> mid ring -> soft outer fade (matches Gaussian QRadialGradient falloff)
        pushTri(out, fx, fy, cCenter, mx0, my0, cMid, mx1, my1, cMid);
        pushTri(out, mx0, my0, cMid, ex0, ey0, cEdge, ex1, ey1, cEdge);
        pushTri(out, mx0, my0, cMid, ex1, ey1, cEdge, mx1, my1, cMid);
    }
}

inline void pushRing(std::vector<Vertex> &out, qreal cx, qreal cy, qreal radius, qreal thickness, Rgba col,
                     int segs = 48) {
    if (radius <= 0.5 || thickness <= 0.0 || col.a == 0)
        return;
    const qreal r0 = qMax<qreal>(0.0, radius - thickness * 0.5);
    const qreal r1 = radius + thickness * 0.5;
    for (int i = 0; i < segs; ++i) {
        const double a0 = (kTwoPi * i) / segs;
        const double a1 = (kTwoPi * (i + 1)) / segs;
        const double ca0 = std::cos(a0), sa0 = std::sin(a0);
        const double ca1 = std::cos(a1), sa1 = std::sin(a1);
        const float ix0 = static_cast<float>(cx + ca0 * r0), iy0 = static_cast<float>(cy + sa0 * r0);
        const float ox0 = static_cast<float>(cx + ca0 * r1), oy0 = static_cast<float>(cy + sa0 * r1);
        const float ix1 = static_cast<float>(cx + ca1 * r0), iy1 = static_cast<float>(cy + sa1 * r0);
        const float ox1 = static_cast<float>(cx + ca1 * r1), oy1 = static_cast<float>(cy + sa1 * r1);
        pushTri(out, ix0, iy0, col, ox0, oy0, col, ox1, oy1, col);
        pushTri(out, ix0, iy0, col, ox1, oy1, col, ix1, iy1, col);
    }
}

inline void pushLine(std::vector<Vertex> &out, qreal x0, qreal y0, qreal x1, qreal y1, qreal widthPx,
                     Rgba col0, Rgba col1, bool roundCaps = false) {
    const qreal dx = x1 - x0;
    const qreal dy = y1 - y0;
    const qreal len = std::hypot(dx, dy);
    if (len < 1e-4 || widthPx <= 0.0 || (col0.a == 0 && col1.a == 0))
        return;
    const qreal half = widthPx * 0.5;
    const qreal nx = (-dy / len) * half;
    const qreal ny = (dx / len) * half;
    const float ax = static_cast<float>(x0 + nx), ay = static_cast<float>(y0 + ny);
    const float bx = static_cast<float>(x0 - nx), by = static_cast<float>(y0 - ny);
    const float cx = static_cast<float>(x1 + nx), cy = static_cast<float>(y1 + ny);
    const float dxp = static_cast<float>(x1 - nx), dyp = static_cast<float>(y1 - ny);
    pushTri(out, ax, ay, col0, bx, by, col0, dxp, dyp, col1);
    pushTri(out, ax, ay, col0, dxp, dyp, col1, cx, cy, col1);
    if (roundCaps && half >= 1.0) {
        pushEllipse(out, x0, y0, half, half, col0, 6);
        pushEllipse(out, x1, y1, half, half, col1, 6);
    }
}

inline void pushRoundedRectOutline(std::vector<Vertex> &out, qreal x, qreal y, qreal w, qreal h,
                                   qreal radius, qreal strokeW, Rgba col) {
    if (w <= 0.0 || h <= 0.0 || strokeW <= 0.0 || col.a == 0)
        return;
    const qreal r = qMin(radius, qMin(w, h) * 0.5);
    const qreal half = strokeW * 0.5;
    // Top, bottom, left, right straight edges
    pushRect(out, x + r, y - half, w - 2.0 * r, strokeW, col);
    pushRect(out, x + r, y + h - half, w - 2.0 * r, strokeW, col);
    pushRect(out, x - half, y + r, strokeW, h - 2.0 * r, col);
    pushRect(out, x + w - half, y + r, strokeW, h - 2.0 * r, col);
    // 4 curved corner arcs
    constexpr int kSegs = 4;
    const qreal cx[4] = {x + r, x + w - r, x + w - r, x + r};
    const qreal cy[4] = {y + r, y + r, y + h - r, y + h - r};
    const double startA[4] = {kTwoPi * 0.5, kTwoPi * 0.75, 0.0, kTwoPi * 0.25};
    const qreal rIn = qMax<qreal>(0.0, r - half);
    const qreal rOut = r + half;
    for (int c = 0; c < 4; ++c) {
        for (int s = 0; s < kSegs; ++s) {
            const double a0 = startA[c] + (kHalfPi * s) / kSegs;
            const double a1 = startA[c] + (kHalfPi * (s + 1)) / kSegs;
            const double ca0 = std::cos(a0), sa0 = std::sin(a0);
            const double ca1 = std::cos(a1), sa1 = std::sin(a1);
            const float ix0 = static_cast<float>(cx[c] + ca0 * rIn), iy0 = static_cast<float>(cy[c] + sa0 * rIn);
            const float ox0 = static_cast<float>(cx[c] + ca0 * rOut), oy0 = static_cast<float>(cy[c] + sa0 * rOut);
            const float ix1 = static_cast<float>(cx[c] + ca1 * rIn), iy1 = static_cast<float>(cy[c] + sa1 * rIn);
            const float ox1 = static_cast<float>(cx[c] + ca1 * rOut), oy1 = static_cast<float>(cy[c] + sa1 * rOut);
            pushTri(out, ix0, iy0, col, ox0, oy0, col, ox1, oy1, col);
            pushTri(out, ix0, iy0, col, ox1, oy1, col, ix1, iy1, col);
        }
    }
}

QColor lerpColor(const QColor &a, const QColor &b, qreal t) {
    const qreal u = qBound<qreal>(0.0, t, 1.0);
    return QColor::fromRgbF(a.redF() + (b.redF() - a.redF()) * u,
                            a.greenF() + (b.greenF() - a.greenF()) * u,
                            a.blueF() + (b.blueF() - a.blueF()) * u,
                            a.alphaF() + (b.alphaF() - a.alphaF()) * u);
}

QColor threeStop(const QColor &c0, const QColor &c1, const QColor &c2, qreal t) {
    const qreal u = qBound<qreal>(0.0, t, 1.0);
    if (u < 0.5)
        return lerpColor(c0, c1, u * 2.0);
    return lerpColor(c1, c2, (u - 0.5) * 2.0);
}

// Exact toward-center Braille dot fill orders from ~/.config/cliamp/plugins/nova.lua.
constexpr quint8 kNovaFillOrders[3][3][8] = {
    {
        {128, 32, 64, 16, 4, 8, 2, 1}, // left, up
        {16, 32, 8, 128, 2, 4, 1, 64}, // left, mid
        {8, 16, 1, 32, 2, 128, 4, 64}, // left, down
    },
    {
        {64, 128, 4, 32, 2, 16, 1, 8}, // mid, up
        {2, 4, 16, 32, 1, 64, 8, 128}, // center
        {1, 8, 2, 16, 4, 32, 64, 128}, // mid, down
    },
    {
        {64, 4, 128, 2, 32, 1, 16, 8}, // right, up
        {2, 4, 1, 64, 16, 32, 8, 128}, // right, mid
        {1, 2, 8, 4, 16, 64, 32, 128}, // right, down
    },
};

// Unicode Braille bit -> (col in {0,1}, row in {0,1,2,3})
constexpr int kBrailleBitCol[8] = {0, 0, 0, 1, 1, 1, 0, 1};
constexpr int kBrailleBitRow[8] = {0, 1, 2, 0, 1, 2, 3, 3};

QColor tubeAmberColor(qreal level, bool hot) {
    if (hot)
        return threeStop(QColor("#dc2626"), QColor("#ff2a2a"), QColor("#ff6b8b"), level);
    if (level < 0.35)
        return lerpColor(QColor("#2c1408"), QColor("#9a3412"), level / 0.35);
    return threeStop(QColor("#c2410c"), QColor("#f59e0b"), QColor("#fef08a"), (level - 0.35) / 0.65);
}

QColor kittColor(int idx) {
    static const QColor kColors[4] = {
        QColor("#e5e7eb"), // White (outer)
        QColor("#22c55e"), // Green
        QColor("#facc15"), // Yellow
        QColor("#ef4444"), // Red (hot center)
    };
    return kColors[qBound(0, idx, 3)];
}

QColor ledTierColor(qreal d) {
    if (d < 0.30)
        return QColor("#4ade80");
    if (d < 0.60)
        return QColor("#22c55e");
    if (d < 0.85)
        return QColor("#facc15");
    return QColor("#ef4444");
}

QColor makeVibrantAlbumColor(const QColor &raw, bool lightBg) {
    if (!raw.isValid())
        return QColor("#f472b6");
    float h = 0.0f, s = 0.0f, l = 0.0f;
    raw.getHslF(&h, &s, &l);
    if (h < 0.0f || s < 0.08f)
        return QColor::fromHslF(0.0f, 0.0f, lightBg ? 0.36f : 0.72f);
    const float liftedS = qBound(0.68f, s * 1.25f, 0.96f);
    const float liftedL = lightBg ? qBound(0.34f, l, 0.50f) : qBound(0.50f, l, 0.66f);
    return QColor::fromHslF(h, liftedS, liftedL);
}

QColor shiftHueL(const QColor &c, float hueDelta, float lightDelta) {
    float h = 0.0f, s = 0.0f, l = 0.0f;
    c.getHslF(&h, &s, &l);
    const float nextL = qBound(0.18f, l + lightDelta, 0.86f);
    if (h < 0.0f || s < 0.08f)
        return QColor::fromHslF(0.0f, 0.0f, nextL);
    float nextH = std::fmod(h + hueDelta, 1.0f);
    if (nextH < 0.0f)
        nextH += 1.0f;
    return QColor::fromHslF(nextH, s, nextL);
}

// Custom root node owning the batched GPU geometry node plus a tiny static
// cached texture node for TubeAmp's 10 frequency labels (only rebuilt on resize/theme).
class VisualizerRootNode : public QSGNode {
public:
    VisualizerRootNode() {
        geomNode = new QSGGeometryNode();
        geom = new QSGGeometry(QSGGeometry::defaultAttributes_ColoredPoint2D(), 0);
        geom->setDrawingMode(QSGGeometry::DrawTriangles);
        geom->setVertexDataPattern(QSGGeometry::StreamPattern);
        geomNode->setGeometry(geom);
        geomNode->setFlag(QSGNode::OwnsGeometry);

        mat = new QSGVertexColorMaterial();
        geomNode->setMaterial(mat);
        geomNode->setFlag(QSGNode::OwnsMaterial);

        appendChildNode(geomNode);
    }

    ~VisualizerRootNode() override {
        delete labelTexture;
    }

    QSGGeometryNode *geomNode = nullptr;
    QSGGeometry *geom = nullptr;
    QSGVertexColorMaterial *mat = nullptr;

    QSGSimpleTextureNode *labelNode = nullptr;
    QSGTexture *labelTexture = nullptr;
    int cachedLabelWidth = 0;
    int cachedLabelDpr = 0;
    bool cachedLabelLight = false;
};

} // namespace

VisualizerItem::VisualizerItem(QQuickItem *parent) : QQuickItem(parent) {
    setFlag(ItemHasContents, true);
    m_verts.reserve(8192);
    rebuildPaletteCache();
    updateTimerInterval();
    connect(&m_timer, &QTimer::timeout, this, &VisualizerItem::tick);
}

VisualizerItem::~VisualizerItem() {
    m_timer.stop();
    disconnect(m_frameSwappedConn);
    disconnect(m_visibilityConn);
    disconnect(m_engineStatusConn);
    if (m_engine && m_analysisAcquired) {
        m_engine->releaseAnalysis();
        m_analysisAcquired = false;
    }
}

void VisualizerItem::updateTimerInterval() {
    int ms = 16; // Full visualizer: silky 60 FPS
    if (m_miniMode)
        ms = m_reducedMotion ? 66 : 33; // Subtle ambient ribbon: crisp 30 FPS
    else if (m_reducedMotion)
        ms = 50;
    m_timer.setInterval(ms);
}

void VisualizerItem::rebuildPaletteCache() {
    m_paletteCache.rainbow = false;
    if (m_palette == QStringLiteral("neon")) {
        m_paletteCache.c0 = QColor("#00f5d4");
        m_paletteCache.c1 = QColor("#9b5de5");
        m_paletteCache.c2 = QColor("#f15bb5");
    } else if (m_palette == QStringLiteral("sunset")) {
        m_paletteCache.c0 = QColor("#ff595e");
        m_paletteCache.c1 = QColor("#ffca3a");
        m_paletteCache.c2 = QColor("#c77dff");
    } else if (m_palette == QStringLiteral("aurora")) {
        m_paletteCache.c0 = QColor("#34d399");
        m_paletteCache.c1 = QColor("#06b6d4");
        m_paletteCache.c2 = QColor("#818cf8");
    } else if (m_palette == QStringLiteral("fire")) {
        m_paletteCache.c0 = QColor("#dc2626");
        m_paletteCache.c1 = QColor("#f97316");
        m_paletteCache.c2 = QColor("#fde047");
    } else if (m_palette == QStringLiteral("ocean")) {
        m_paletteCache.c0 = QColor("#2563eb");
        m_paletteCache.c1 = QColor("#38bdf8");
        m_paletteCache.c2 = QColor("#a5f3fc");
    } else if (m_palette == QStringLiteral("rainbow")) {
        m_paletteCache.rainbow = true;
    } else if (m_palette == QStringLiteral("custom") && m_customColor.isValid()) {
        m_paletteCache.c0 = m_customColor.darker(135);
        m_paletteCache.c1 = m_customColor;
        m_paletteCache.c2 = m_customColor.lighter(135);
    } else if (m_palette == QStringLiteral("auto")) {
        const bool lightBg = m_background.alpha() > 0 && m_background.lightness() > 140;
        const QColor mid = makeVibrantAlbumColor(m_accent, lightBg);
        m_paletteCache.c0 = shiftHueL(mid, -24.0f / 360.0f, lightBg ? -0.06f : -0.11f);
        m_paletteCache.c1 = mid;
        m_paletteCache.c2 = shiftHueL(mid, 26.0f / 360.0f, lightBg ? 0.10f : 0.14f);
    } else {
        m_paletteCache.c0 = m_accent.darker(135);
        m_paletteCache.c1 = m_accent;
        m_paletteCache.c2 = m_accent.lighter(135);
    }
}

void VisualizerItem::requestRedraw() {
    m_idleSettledFrames = 0;
    m_framePending.store(false, std::memory_order_release);
    update();
}

void VisualizerItem::attachWindow(QQuickWindow *win) {
    if (m_connectedWindow == win)
        return;
    disconnect(m_frameSwappedConn);
    disconnect(m_visibilityConn);
    m_connectedWindow = win;
    m_framePending.store(false, std::memory_order_release);
    if (!win)
        return;
    // DirectConnection is lock-free & safe: clears pending flag on render thread
    // as soon as the compositor actually presents our frame.
    m_frameSwappedConn = connect(
        win, &QQuickWindow::frameSwapped, this,
        [this]() { m_framePending.store(false, std::memory_order_release); }, Qt::DirectConnection);
    m_visibilityConn = connect(win, &QWindow::visibilityChanged, this, [this]() {
        m_framePending.store(false, std::memory_order_release);
        syncActiveState();
    });
    syncActiveState();
}

void VisualizerItem::itemChange(ItemChange change, const ItemChangeData &value) {
    QQuickItem::itemChange(change, value);
    if (change == ItemSceneChange) {
        attachWindow(value.window);
    } else if (change == ItemVisibleHasChanged) {
        m_framePending.store(false, std::memory_order_release);
        syncActiveState();
    }
}

void VisualizerItem::setAccent(const QColor &color) {
    if (m_accent == color)
        return;
    m_accent = color;
    rebuildPaletteCache();
    emit accentChanged();
    emit primaryColorChanged();
    requestRedraw();
}

void VisualizerItem::setBackground(const QColor &color) {
    if (m_background == color)
        return;
    m_background = color;
    rebuildPaletteCache();
    emit backgroundChanged();
    requestRedraw();
}

void VisualizerItem::setActive(bool active) {
    if (m_active == active)
        return;
    m_active = active;
    m_idleSettledFrames = 0;
    syncActiveState();
    emit activeChanged();
    requestRedraw();
}

void VisualizerItem::setMode(int mode) {
    const int clamped = qBound(0, mode, 10);
    if (m_mode == clamped)
        return;
    m_mode = clamped;
    m_idleSettledFrames = 0;
    emit modeChanged();
    emit primaryColorChanged();
    syncActiveState();
    requestRedraw();
}

void VisualizerItem::setReducedMotion(bool reduced) {
    if (m_reducedMotion == reduced)
        return;
    m_reducedMotion = reduced;
    updateTimerInterval();
    emit reducedMotionChanged();
}

void VisualizerItem::setColorPalette(const QString &palette) {
    if (m_palette == palette)
        return;
    m_palette = palette;
    rebuildPaletteCache();
    emit styleChanged();
    emit primaryColorChanged();
    requestRedraw();
}

void VisualizerItem::setCustomColor(const QColor &color) {
    if (!color.isValid() || m_customColor == color)
        return;
    m_customColor = color;
    rebuildPaletteCache();
    emit styleChanged();
    emit primaryColorChanged();
    requestRedraw();
}

void VisualizerItem::setSensitivity(qreal sensitivity) {
    const qreal clamped = qBound<qreal>(0.4, sensitivity, 2.2);
    if (qFuzzyCompare(m_sensitivity, clamped))
        return;
    m_sensitivity = clamped;
    emit styleChanged();
    requestRedraw();
}

void VisualizerItem::setBarStyle(const QString &style) {
    if (m_barStyle == style)
        return;
    m_barStyle = style;
    emit styleChanged();
    requestRedraw();
}

void VisualizerItem::setPeakCaps(bool enabled) {
    if (m_peakCaps == enabled)
        return;
    m_peakCaps = enabled;
    emit styleChanged();
    requestRedraw();
}

void VisualizerItem::setShowGrid(bool enabled) {
    if (m_showGrid == enabled)
        return;
    m_showGrid = enabled;
    emit styleChanged();
    requestRedraw();
}

void VisualizerItem::setBloomSpin(bool enabled) {
    if (m_bloomSpin == enabled)
        return;
    m_bloomSpin = enabled;
    emit styleChanged();
    requestRedraw();
}

void VisualizerItem::setTrackTitle(const QString &title) {
    if (m_trackTitle == title)
        return;
    m_trackTitle = title;
    emit trackInfoChanged();
}

void VisualizerItem::setTrackArtist(const QString &artist) {
    if (m_trackArtist == artist)
        return;
    m_trackArtist = artist;
    emit trackInfoChanged();
}

void VisualizerItem::setHideCenterBanner(bool hide) {
    if (m_hideCenterBanner == hide)
        return;
    m_hideCenterBanner = hide;
    emit styleChanged();
}

void VisualizerItem::setMiniMode(bool mini) {
    if (m_miniMode == mini)
        return;
    m_miniMode = mini;
    updateTimerInterval();
    emit styleChanged();
    requestRedraw();
}

void VisualizerItem::setEngine(QObject *engine) {
    auto *audio = qobject_cast<AudioEngine *>(engine);
    if (m_engine == audio)
        return;
    disconnect(m_engineStatusConn);
    if (m_engine && m_analysisAcquired) {
        m_engine->releaseAnalysis();
        m_analysisAcquired = false;
    }
    m_engine = audio;
    if (m_engine) {
        m_engineStatusConn = connect(m_engine, &AudioEngine::statusChanged, this, [this]() {
            m_idleSettledFrames = 0;
            syncActiveState();
        });
    }
    syncActiveState();
    emit engineChanged();
}

QColor VisualizerItem::samplePalette(qreal t, qreal energy) const {
    const qreal u = qBound<qreal>(0.0, t, 1.0);
    QColor base;
    if (m_paletteCache.rainbow) {
        const qreal hue = std::fmod(u * 0.92 + m_shaderTime * 0.04, 1.0);
        base = QColor::fromHslF(hue < 0.0 ? hue + 1.0 : hue, 0.92, 0.58);
    } else {
        base = threeStop(m_paletteCache.c0, m_paletteCache.c1, m_paletteCache.c2, u);
    }
    if (energy > 0.01)
        return base.lighter(100 + static_cast<int>(qBound<qreal>(0.0, energy, 1.0) * 32.0));
    return base;
}

QColor VisualizerItem::primaryColor() const {
    if (m_palette == QStringLiteral("classic")) {
        if (m_mode == 8)
            return QColor("#f59e0b"); // TubeAmp warm amber
        if (m_mode == 9)
            return QColor("#ef4444"); // Nightrider K.I.T.T. red
        if (m_mode == 10)
            return QColor("#22c55e"); // LED Burst green
    }
    return samplePalette(0.45, 0.0);
}

bool VisualizerItem::hasIdleAnimation() const {
    if (m_miniMode)
        return false;
    // Nebula, Tunnel, Nova breathing wall, Nightrider K.I.T.T. sweep, or Rainbow cycling
    return m_mode == 4 || m_mode == 5 || m_mode == 7 || m_mode == 9
           || m_paletteCache.rainbow;
}

void VisualizerItem::computeTenBands(std::array<qreal, 10> &outBands) const {
    constexpr int kBins = AudioAnalysisFrame::kSpectrumBands;
    for (int i = 0; i < 10; ++i) {
        const int b0 = (i * kBins) / 10;
        const int b1 = qMax(b0 + 1, ((i + 1) * kBins) / 10);
        qreal peak = 0.0;
        qreal sum = 0.0;
        for (int b = b0; b < b1 && b < kBins; ++b) {
            const qreal v = static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(b)]);
            peak = qMax(peak, v);
            sum += v;
        }
        const qreal avg = sum / static_cast<qreal>(b1 - b0);
        outBands[static_cast<size_t>(i)] = qBound<qreal>(0.0, (peak * 0.65 + avg * 0.35) * m_sensitivity, 1.0);
    }
}

void VisualizerItem::syncActiveState() {
    const QQuickWindow *win = window();
    const bool windowHidden = win && (win->visibility() == QWindow::Minimized
                                      || win->visibility() == QWindow::Hidden);
    const bool effectivelyActive = m_active && m_engine != nullptr && !windowHidden;
    const bool audioPlaying = m_engine && (m_engine->status() == AudioEngine::Status::Playing);

    // Only keep GStreamer's FFT tap attached when active AND playing.
    const bool wantAnalysis = effectivelyActive && audioPlaying;
    if (wantAnalysis && !m_analysisAcquired) {
        m_engine->acquireAnalysis();
        m_analysisAcquired = true;
    } else if (!wantAnalysis && m_analysisAcquired) {
        if (m_engine)
            m_engine->releaseAnalysis();
        m_analysisAcquired = false;
    }

    const bool shouldTick = effectivelyActive && (audioPlaying || hasIdleAnimation() || m_idleSettledFrames < 48);
    if (shouldTick) {
        m_framePending.store(false, std::memory_order_release);
        if (!m_timer.isActive())
            m_timer.start();
    } else {
        m_timer.stop();
        if (!effectivelyActive) {
            m_history.clear();
            m_frame = AudioAnalysisFrame{};
            if (m_receivingAudio) {
                m_receivingAudio = false;
                emit telemetryChanged();
            }
        }
    }
}

void VisualizerItem::tick() {
    if (!m_engine)
        return;

    // Wayland/Hyprland occlusion backpressure: if our previous painted frame has
    // not been swapped by the compositor yet (e.g. window is on another workspace),
    // skip CPU work until frameSwapped fires.
    if (m_framePending.load(std::memory_order_acquire) && (m_miniMode || (m_mode != 4 && m_mode != 5)))
        return;

    m_frame = m_engine->sampleAnalysis();
    const qreal dt = m_miniMode ? (m_reducedMotion ? 0.066 : 0.033)
                                : (m_reducedMotion ? 0.012 : 0.016);

    if (m_miniMode) {
        // Fast path for the subtle bottom-bar / mini-player ribbon: skip 10-band,
        // Nova, Nightrider, waveform history, and telemetry signals completely.
        if (m_paletteCache.rainbow)
            m_shaderTime += dt;
        if (!m_frame.active) {
            if (++m_idleSettledFrames > 24 && !m_paletteCache.rainbow) {
                m_timer.stop();
                return;
            }
        } else {
            m_idleSettledFrames = 0;
        }
        if (window() && window()->isExposed())
            m_framePending.store(true, std::memory_order_release);
        update();
        return;
    }

    const qreal reactiveBass = bassLevel();
    m_shaderTime += dt * (1.0 + reactiveBass * (m_reducedMotion ? 0.25 : 0.85));
    if (m_mode == 3 && m_bloomSpin && !m_reducedMotion)
        m_bloomAngle += dt * (0.18 + midLevel() * 0.55);

    // Only compute 10-band state for modes that use it (Nova 7, TubeAmp 8, Nightrider 9, LED Burst 10).
    if (m_mode >= 7 && m_mode <= 10) {
        std::array<qreal, 10> tenBands{};
        computeTenBands(tenBands);

        if (m_mode == 8 || m_mode == 10) {
            for (int i = 0; i < 10; ++i) {
                const qreal raw = tenBands[static_cast<size_t>(i)];
                qreal &sm = m_tenSmoothed[static_cast<size_t>(i)];
                sm += (raw - sm) * (raw > sm ? 0.48 : 0.14);

                qreal &pk = m_tenPeaks[static_cast<size_t>(i)];
                int &age = m_tenPeakAge[static_cast<size_t>(i)];
                if (sm >= pk) {
                    pk = sm;
                    age = 0;
                } else {
                    ++age;
                    if (age > 14)
                        pk = qMax(sm, pk - 0.014);
                }
            }
        }

        if (m_mode == 7) {
            constexpr qreal kAttack = 0.45;
            constexpr qreal kRelease = 0.12;
            constexpr qreal kOverdrive = 0.78;
            constexpr qreal kSustain = 0.86;
            constexpr qreal kBloomAttack = 0.55;
            constexpr qreal kBloomRelease = 0.10;

            for (int i = 0; i < 10; ++i) {
                const qreal raw = qBound<qreal>(0.0, tenBands[static_cast<size_t>(i)] * (1.0 + 0.25 * i / 9.0), 1.0);
                qreal &sm = m_novaSmoothed[static_cast<size_t>(i)];
                sm += (raw - sm) * (raw > sm ? kAttack : kRelease);
                m_novaEffective[static_cast<size_t>(i)] = sm;
            }
            for (int i = 0; i < 2; ++i) {
                const qreal s = m_novaSmoothed[static_cast<size_t>(i)];
                const bool onset = (s >= kOverdrive) && (s >= m_novaBassBase[static_cast<size_t>(i)] + 0.14);
                if (onset && s > m_novaHeat[static_cast<size_t>(i)])
                    m_novaHeat[static_cast<size_t>(i)] = s;
                else
                    m_novaHeat[static_cast<size_t>(i)] = qMax(s, m_novaHeat[static_cast<size_t>(i)] * kSustain);
                m_novaEffective[static_cast<size_t>(i)] =
                    qMax(m_novaEffective[static_cast<size_t>(i)], m_novaHeat[static_cast<size_t>(i)]);
                m_novaBassBase[static_cast<size_t>(i)] += (s - m_novaBassBase[static_cast<size_t>(i)]) * 0.04;
            }
            for (int i = 0; i < 10; ++i)
                m_novaBleed[static_cast<size_t>(i)] *= kSustain;
            for (int i = 0; i < 2; ++i) {
                if (m_novaHeat[static_cast<size_t>(i)] >= 0.88) {
                    const qreal over = (m_novaHeat[static_cast<size_t>(i)] - 0.88) / 0.12;
                    const qreal spill = 0.45 * over;
                    m_novaEffective[static_cast<size_t>(i + 1)] =
                        qMin<qreal>(1.0, m_novaEffective[static_cast<size_t>(i + 1)] + spill);
                    m_novaBleed[static_cast<size_t>(i + 1)] = qMax(m_novaBleed[static_cast<size_t>(i + 1)], spill);
                    if (i + 2 < 10)
                        m_novaBleed[static_cast<size_t>(i + 2)] = qMax(m_novaBleed[static_cast<size_t>(i + 2)], spill * 0.5);
                }
            }
            for (int i = 0; i < 10; ++i) {
                const qreal target = m_novaEffective[static_cast<size_t>(i)];
                qreal &bl = m_novaBloom[static_cast<size_t>(i)];
                bl += (target - bl) * (target > bl ? kBloomAttack : kBloomRelease);
                bl = qMin<qreal>(1.0, bl + m_novaBleed[static_cast<size_t>(i)]);
            }
        }

        if (m_mode == 9) {
            qreal peak = 0.0;
            for (qreal v : tenBands)
                peak = qMax(peak, v);
            if (peak < 0.025)
                ++m_silentFrames;
            else
                m_silentFrames = 0;
            const qreal sweepRate = m_reducedMotion ? 0.35 : 0.85;
            m_nightriderPhase = std::fmod(m_nightriderPhase + dt * sweepRate, 2.0);
        }
    }

    // Only keep waveform phosphor history for modes that actually draw it (Hybrid 0, Scope 2).
    const bool needsHistory = (m_mode == 0 || m_mode == 2);
    if (needsHistory) {
        if (m_frame.active) {
            m_history.push_back(m_frame.waveform);
            while (m_history.size() > (m_reducedMotion ? 4 : kHistoryFrames))
                m_history.pop_front();
        } else if (!m_history.empty()) {
            m_history.pop_front();
        }
    } else if (!m_history.empty()) {
        m_history.clear();
    }

    if (m_frame.active) {
        ++m_frameCount;
        m_idleSettledFrames = 0;
    } else {
        ++m_idleSettledFrames;
    }

    if (m_receivingAudio != m_frame.active || (m_frame.active && (m_frameCount % 6 == 0))) {
        m_receivingAudio = m_frame.active;
        emit telemetryChanged();
    }
    if (m_paletteCache.rainbow && (m_frameCount % 3 == 0))
        emit primaryColorChanged();

    // Auto-sleep static modes once bars & peaks finish decaying when paused.
    if (!m_frame.active && m_history.empty() && !hasIdleAnimation() && m_idleSettledFrames >= 48) {
        m_timer.stop();
        update();
        return;
    }

    if (m_mode == 4 || m_mode == 5) {
        emit shaderUniformsChanged();
    } else {
        if (window() && window()->isExposed())
            m_framePending.store(true, std::memory_order_release);
        update();
    }
}

QSGNode *VisualizerItem::updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *) {
    auto *root = static_cast<VisualizerRootNode *>(oldNode);
    if (!root)
        root = new VisualizerRootNode();

    const QRectF bounds(0.0, 0.0, width(), height());
    m_verts.clear();

    const bool showTubeLabels = (!m_miniMode && m_mode == 8 && bounds.width() > 20.0 && bounds.height() > 40.0);

    if (bounds.width() > 1.0 && bounds.height() > 1.0) {
        if (m_miniMode) {
            buildMiniRibbonGeometry(bounds);
        } else {
            const QColor stageBg =
                m_background.lightness() > 140 ? m_background.darker(104) : m_background.darker(150);
            pushRect(m_verts, 0.0, 0.0, bounds.width(), bounds.height(), premultiply(stageBg));

            const QColor leadColor = primaryColor();
            if (m_showGrid) {
                QColor halo = leadColor;
                halo.setAlphaF(qBound<qreal>(0.07, 0.10 + bassLevel() * 0.14, 0.32));
                pushRadialGlow(m_verts, bounds.width() * 0.5, bounds.height() * 0.18,
                               bounds.width() * 0.72, bounds.width() * 0.72, halo, 32);

                QColor grid = leadColor;
                grid.setAlphaF(0.06);
                const Rgba gridRgba = premultiply(grid);
                for (int i = 1; i <= 3; ++i) {
                    const qreal y = bounds.height() * (i / 4.0);
                    pushRect(m_verts, 16.0, y - 0.5, bounds.width() - 32.0, 1.0, gridRgba);
                }
            }

            const QRectF inner = bounds.adjusted(20.0, 20.0, -20.0, -20.0);
            switch (m_mode) {
            case 0:
                buildSpectrumBarsGeometry(inner, true);
                break;
            case 1:
                buildSpectrumBarsGeometry(inner, false);
                break;
            case 2:
                buildOscilloscopeGeometry(inner, true);
                break;
            case 3:
                buildRadialBloomGeometry(inner);
                break;
            case 6:
                buildCliampBricksGeometry(inner);
                break;
            case 7:
                buildCliampNovaGeometry(inner);
                break;
            case 8:
                buildCliampTubeAmpGeometry(inner);
                break;
            case 9:
                buildCliampNightriderGeometry(inner);
                break;
            case 10:
                buildCliampLedBurstGeometry(inner);
                break;
            default:
                buildRadialBloomGeometry(inner);
                break;
            }
        }
    }

    const int count = static_cast<int>(m_verts.size());
    root->geom->allocate(count);
    if (count > 0) {
        std::memcpy(root->geom->vertexData(), m_verts.data(),
                    static_cast<size_t>(count) * sizeof(Vertex));
    }
    root->geomNode->markDirty(QSGNode::DirtyGeometry);

    // Static cached texture strip for TubeAmp's 10 frequency chassis labels (32 .. 16k).
    // Rendered ONLY when size, DPR, or theme light/dark changes — zero per-frame uploads.
    if (showTubeLabels && window()) {
        const QRectF inner = bounds.adjusted(20.0, 20.0, -20.0, -20.0);
        const qreal marginX = qMin(inner.width() * 0.06, 48.0);
        const QRectF chassis = inner.adjusted(marginX, 12.0, -marginX, -12.0);
        const qreal labelH = 22.0;
        const int stripW = qMax(100, static_cast<int>(std::round(chassis.width())));
        const int dprKey = qMax(100, static_cast<int>(std::round(window()->effectiveDevicePixelRatio() * 100.0)));
        const bool isLight = m_background.lightness() > 140;

        if (!root->labelTexture || root->cachedLabelWidth != stripW
            || root->cachedLabelDpr != dprKey || root->cachedLabelLight != isLight) {
            static const char *kLabels[10] = {"32", "64", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"};
            const qreal dpr = dprKey / 100.0;
            QImage img(qMax(1, static_cast<int>(std::round(stripW * dpr))),
                       qMax(1, static_cast<int>(std::round(labelH * dpr))),
                       QImage::Format_ARGB32_Premultiplied);
            img.setDevicePixelRatio(dpr);
            img.fill(Qt::transparent);

            QPainter p(&img);
            p.setRenderHint(QPainter::TextAntialiasing, true);
            QFont lblFont = QFontDatabase::systemFont(QFontDatabase::FixedFont);
            lblFont.setPixelSize(11);
            p.setFont(lblFont);
            p.setPen(isLight ? QColor("#334155") : QColor("#a1a1aa"));
            const qreal slot = static_cast<qreal>(stripW) / 10.0;
            for (int i = 0; i < 10; ++i)
                p.drawText(QRectF(i * slot, 0.0, slot, labelH), Qt::AlignCenter, QLatin1String(kLabels[i]));
            p.end();

            delete root->labelTexture;
            root->labelTexture = window()->createTextureFromImage(img);
            root->cachedLabelWidth = stripW;
            root->cachedLabelDpr = dprKey;
            root->cachedLabelLight = isLight;
        }

        if (!root->labelNode) {
            root->labelNode = new QSGSimpleTextureNode();
            root->appendChildNode(root->labelNode);
        }
        root->labelNode->setTexture(root->labelTexture);
        root->labelNode->setFiltering(QSGTexture::Linear);
        const qreal tubeBot = chassis.bottom() - labelH - 20.0 - 18.0;
        root->labelNode->setRect(QRectF(chassis.left(), tubeBot + 30.0, chassis.width(), labelH));
    } else if (root->labelNode) {
        root->removeChildNode(root->labelNode);
        delete root->labelNode;
        root->labelNode = nullptr;
    }

    return root;
}

// Mode 6: cliamp "Bricks" — chunky stacked glowing brick columns with peak-hold bricks.
void VisualizerItem::buildCliampBricksGeometry(const QRectF &rect) {
    constexpr int kCols = 32;
    const qreal slotW = rect.width() / kCols;
    const qreal gapX = qMax(3.0, slotW * 0.18);
    const qreal brickW = qMax(6.0, slotW - gapX);
    const qreal brickH = 10.0;
    const qreal gapY = 4.0;
    const int totalRows = qMax(4, static_cast<int>(rect.height() / (brickH + gapY)));
    const bool isGlow = (m_barStyle == QStringLiteral("glow"));
    const bool isMirror = (m_barStyle == QStringLiteral("mirror"));
    const bool isAuto = (m_palette == QStringLiteral("auto"));

    for (int c = 0; c < kCols; ++c) {
        const int b0 = (c * AudioAnalysisFrame::kSpectrumBands) / kCols;
        const int b1 = qMax(b0 + 1, ((c + 1) * AudioAnalysisFrame::kSpectrumBands) / kCols);
        qreal level = 0.0;
        qreal peak = 0.0;
        for (int b = b0; b < b1 && b < AudioAnalysisFrame::kSpectrumBands; ++b) {
            level = qMax(level, static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(b)]) * m_sensitivity);
            peak = qMax(peak, static_cast<qreal>(m_frame.peaks[static_cast<size_t>(b)]) * m_sensitivity);
        }
        level = qBound<qreal>(0.02, level, 1.0);
        peak = qBound<qreal>(0.02, peak, 1.0);

        const qreal x = rect.left() + c * slotW + gapX * 0.5;
        const qreal freqT = static_cast<qreal>(c) / static_cast<qreal>(kCols - 1);
        const Rgba offRgba = premultiplyWithAlpha(samplePalette(freqT, 0.0), isMirror ? 0.06 : 0.055);

        if (isMirror) {
            const int halfRows = totalRows / 2;
            const int lit = qMax(1, static_cast<int>(level * halfRows + 0.5));
            const int pkRow = static_cast<int>(peak * halfRows + 0.5);
            const qreal midY = rect.center().y();
            for (int r = 0; r < halfRows; ++r) {
                const qreal heightT = static_cast<qreal>(r) / static_cast<qreal>(qMax(1, halfRows - 1));
                const bool isLit = (r < lit);
                const bool isPeak = m_peakCaps && (r == pkRow) && (pkRow >= lit);
                const qreal yUp = midY - (r + 1) * (brickH + gapY) + gapY * 0.5;
                const qreal yDn = midY + r * (brickH + gapY) + gapY * 0.5;
                if (isLit || isPeak) {
                    QColor col = samplePalette(freqT, heightT * 0.65);
                    if (isPeak)
                        col = lerpColor(col, QColor(Qt::white), 0.55);
                    if (isGlow) {
                        const Rgba h = premultiplyWithAlpha(col, 0.24);
                        pushRoundedRect(m_verts, x - 2.0, yUp - 2.0, brickW + 4.0, brickH + 4.0, 3.0, h);
                        pushRoundedRect(m_verts, x - 2.0, yDn - 2.0, brickW + 4.0, brickH + 4.0, 3.0, h);
                    }
                    const Rgba solid = premultiply(col);
                    pushRoundedRect(m_verts, x, yUp, brickW, brickH, 2.0, solid);
                    pushRoundedRect(m_verts, x, yDn, brickW, brickH, 2.0, solid);
                } else {
                    pushRect(m_verts, x, yUp, brickW, brickH, offRgba);
                    pushRect(m_verts, x, yDn, brickW, brickH, offRgba);
                }
            }
            continue;
        }

        const int lit = qMax(1, static_cast<int>(level * totalRows + 0.5));
        const int pkRow = qMin(totalRows - 1, static_cast<int>(peak * totalRows));
        for (int r = 0; r < totalRows; ++r) {
            const qreal y = rect.bottom() - (r + 1) * (brickH + gapY) + gapY;
            if (y < rect.top())
                break;
            const qreal heightT = static_cast<qreal>(r) / static_cast<qreal>(qMax(1, totalRows - 1));
            const bool isLit = (r < lit);
            const bool isPeak = m_peakCaps && (r == pkRow) && (pkRow >= lit);
            if (isLit || isPeak) {
                QColor col = samplePalette(isAuto ? heightT : freqT, heightT * 0.65);
                if (isPeak)
                    col = lerpColor(col, QColor(Qt::white), 0.6);
                if (isGlow)
                    pushRoundedRect(m_verts, x - 2.0, y - 2.0, brickW + 4.0, brickH + 4.0, 3.0,
                                    premultiplyWithAlpha(col, 0.24));
                pushRoundedRect(m_verts, x, y, brickW, brickH, 2.0, premultiply(col));
            } else {
                pushRect(m_verts, x, y, brickW, brickH, offRgba);
            }
        }
    }
}

// Mode 0 (Hybrid) & Mode 1 (Spectrum)
void VisualizerItem::buildSpectrumBarsGeometry(const QRectF &rect, bool withScope) {
    constexpr int kBars = AudioAnalysisFrame::kSpectrumBands;
    const qreal scopeReserve = withScope ? rect.height() * 0.30 : 0.0;
    const QRectF barRect(rect.left(), rect.top() + scopeReserve, rect.width(), rect.height() - scopeReserve);
    const qreal slot = barRect.width() / kBars;
    const qreal gap = qMax(1.5, slot * 0.22);
    const qreal barW = qMax(2.0, slot - gap);
    const qreal barRad = qMin(3.0, barW * 0.4);
    const bool isMirror = (m_barStyle == QStringLiteral("mirror"));
    const bool isLed = (m_barStyle == QStringLiteral("led"));
    const bool isGlow = (m_barStyle == QStringLiteral("glow"));

    for (int i = 0; i < kBars; ++i) {
        const qreal freqT = static_cast<qreal>(i) / static_cast<qreal>(kBars - 1);
        const qreal raw = static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(i)]) * m_sensitivity;
        const qreal level = qBound<qreal>(0.015, raw, 1.0);
        const qreal x = barRect.left() + i * slot + gap * 0.5;
        const QColor barColor = samplePalette(freqT, level * 0.4);

        if (isMirror) {
            const qreal halfH = level * (barRect.height() * 0.48);
            const qreal midY = barRect.center().y();
            if (isGlow) {
                pushRoundedRect(m_verts, x - 2.0, midY - halfH - 2.0, barW + 4.0, halfH * 2.0 + 4.0, 4.0,
                                premultiplyWithAlpha(barColor, 0.24));
            }
            pushVGradRoundedRect(m_verts, x, midY - halfH, barW, halfH * 2.0, barRad,
                                 barColor.lighter(135), barColor.darker(120));
            if (m_peakCaps) {
                const qreal peak =
                    qBound<qreal>(0.02, static_cast<qreal>(m_frame.peaks[static_cast<size_t>(i)]) * m_sensitivity, 1.0);
                if (peak > 0.04) {
                    const qreal pOff = peak * (barRect.height() * 0.48);
                    const Rgba cap = premultiplyWithAlpha(barColor.lighter(160), 0.92);
                    pushRoundedRect(m_verts, x, qMax(barRect.top(), midY - pOff - 3.0), barW, 2.5, 1.0, cap);
                    pushRoundedRect(m_verts, x, qMin(barRect.bottom() - 2.5, midY + pOff + 0.5), barW, 2.5, 1.0, cap);
                }
            }
            continue;
        }

        const qreal h = level * barRect.height();
        const qreal y = barRect.bottom() - h;

        if (isLed) {
            constexpr qreal kSegH = 5.0;
            constexpr qreal kSegGap = 2.5;
            const int litCount = qMax(1, static_cast<int>(h / (kSegH + kSegGap)));
            for (int seg = 0; seg < litCount; ++seg) {
                const qreal sy = barRect.bottom() - (seg + 1) * (kSegH + kSegGap) + kSegGap;
                if (sy < barRect.top())
                    break;
                const qreal heightRatio = qBound<qreal>(0.0, (barRect.bottom() - sy) / barRect.height(), 1.0);
                const QColor segCol = samplePalette(freqT, heightRatio * 0.65);
                pushRoundedRect(m_verts, x, sy, barW, kSegH, 1.5,
                                premultiplyWithAlpha(segCol, 0.75 + heightRatio * 0.25));
            }
        } else {
            QColor low = barColor.darker(145);
            low.setAlphaF(0.78);
            QColor high = lerpColor(barColor, barColor.lighter(140), qBound<qreal>(0.0, level, 1.0));
            high.setAlphaF(1.0);
            if (isGlow) {
                pushRoundedRect(m_verts, x - 2.5, qMax(barRect.top(), y - 3.0), barW + 5.0, h + 3.0, 4.0,
                                premultiplyWithAlpha(barColor, 0.26));
            }
            pushVGradRoundedRect(m_verts, x, y, barW, h, barRad, high, low);
        }

        if (m_peakCaps) {
            const qreal peak = static_cast<qreal>(m_frame.peaks[static_cast<size_t>(i)]) * m_sensitivity;
            if (peak > 0.03) {
                const qreal py = barRect.bottom() - qBound<qreal>(0.02, peak, 1.0) * barRect.height() - 3.0;
                pushRoundedRect(m_verts, x, qMax(barRect.top(), py), barW, 2.5, 1.0,
                                premultiplyWithAlpha(barColor.lighter(160), 0.94));
            }
        }
    }

    if (withScope) {
        const QRectF scopeRect(rect.left(), rect.top(), rect.width(), rect.height() * 0.28);
        buildOscilloscopeGeometry(scopeRect, false);
    }
}

// Mode 3: Omelody Radial Bloom
void VisualizerItem::buildRadialBloomGeometry(const QRectF &rect) {
    constexpr int kBars = AudioAnalysisFrame::kSpectrumBands;
    const QPointF center = rect.center();
    const qreal minDim = qMin(rect.width(), rect.height());
    const qreal baseR = minDim * (0.19 + qMin<qreal>(0.10, bassLevel() * 0.065));
    const qreal maxReach = minDim * 0.27;
    const bool isGlow = (m_barStyle == QStringLiteral("glow"));
    const bool isMirror = (m_barStyle == QStringLiteral("mirror"));

    if (m_showGrid || isGlow) {
        QColor c0 = samplePalette(0.5, rmsLevel() * 0.5);
        c0.setAlphaF(qBound<qreal>(0.10, (isGlow ? 0.28 : 0.16) + bassLevel() * 0.22, 0.52));
        pushRadialGlow(m_verts, center.x(), center.y(), baseR * 1.9, baseR * 1.9, c0, 32);
    }

    const QColor ringColor = samplePalette(0.35, rmsLevel() * 0.4);
    pushRing(m_verts, center.x(), center.y(), baseR - 6.0, isGlow ? 3.0 : 2.0,
             premultiplyWithAlpha(ringColor, qBound<qreal>(0.25, 0.30 + rmsLevel() * 0.45, 0.90)), 56);

    const qreal rayW = qMax(2.2, minDim * 0.0085);
    for (int i = 0; i < kBars; ++i) {
        const qreal freqT = static_cast<qreal>(i) / static_cast<qreal>(kBars);
        const double angle = freqT * kTwoPi - kTwoPi * 0.25 + m_bloomAngle;
        const double ca = std::cos(angle), sa = std::sin(angle);
        const qreal level =
            qBound<qreal>(0.04, static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(i)]) * m_sensitivity, 1.0);
        const qreal r0 = isMirror ? qMax<qreal>(baseR * 0.45, baseR - level * maxReach * 0.35) : baseR;
        const qreal r1 = baseR + level * maxReach;
        const qreal x0 = center.x() + ca * r0, y0 = center.y() + sa * r0;
        const qreal x1 = center.x() + ca * r1, y1 = center.y() + sa * r1;

        const QColor ray = samplePalette(freqT, level * 0.55);
        if (isGlow) {
            const Rgba halo = premultiplyWithAlpha(ray, 0.28);
            pushLine(m_verts, x0, y0, x1, y1, rayW * 2.4, halo, halo, true);
        }
        const Rgba rayRgba = premultiplyWithAlpha(ray, 0.60 + level * 0.40);
        pushLine(m_verts, x0, y0, x1, y1, rayW, rayRgba, rayRgba, true);

        if (m_peakCaps) {
            const qreal peak =
                qBound<qreal>(0.04, static_cast<qreal>(m_frame.peaks[static_cast<size_t>(i)]) * m_sensitivity, 1.0);
            const qreal pr = baseR + peak * maxReach + 5.0;
            const qreal dotR = qMax(1.6, rayW * 0.45);
            pushEllipse(m_verts, center.x() + ca * pr, center.y() + sa * pr, dotR, dotR,
                        premultiplyWithAlpha(ray.lighter(155), 0.9), 8);
        }
    }

    constexpr int kPts = AudioAnalysisFrame::kWaveformPoints;
    const Rgba waveCol = premultiplyWithAlpha(samplePalette(0.65, 0.55), 0.88);
    const qreal strokeW = isGlow ? 2.4 : 1.8;
    qreal prevX = 0.0, prevY = 0.0;
    for (int i = 0; i <= kPts; ++i) {
        const int idx = i % kPts;
        const double angle = (static_cast<double>(idx) / kPts) * kTwoPi - m_bloomAngle * 0.5;
        const qreal sample =
            qBound<qreal>(-1.0, static_cast<qreal>(m_frame.waveform[static_cast<size_t>(idx)]) * m_sensitivity, 1.0);
        const qreal r = baseR * 0.62 + sample * (baseR * 0.28);
        const qreal px = center.x() + std::cos(angle) * r;
        const qreal py = center.y() + std::sin(angle) * r;
        if (i > 0)
            pushLine(m_verts, prevX, prevY, px, py, strokeW, waveCol, waveCol, false);
        prevX = px;
        prevY = py;
    }
}

// Mode 7: Exact GPU port of cliamp nova.lua — concentric 10-band Braille Light Wall
// Renders exact 2x4 Braille dot patterns as crisp GPU quads (zero font shaping!).
void VisualizerItem::buildCliampNovaGeometry(const QRectF &rect) {
    const int cols = qBound(34, static_cast<int>(rect.width() / 13.0), 86);
    const int rows = qBound(14, static_cast<int>(rect.height() / 20.0), 34);
    const qreal cellW = rect.width() / cols;
    const qreal cellH = rect.height() / rows;
    const bool isGlow = (m_barStyle == QStringLiteral("glow"));
    const bool isDiamond = (m_barStyle == QStringLiteral("mirror"));
    const bool isAuto = (m_palette == QStringLiteral("auto"));

    const qreal cx = (cols - 1) * 0.5;
    const qreal cy = (rows - 1) * 0.5;
    const qreal cellAspect = cellW / qMax<qreal>(1.0, cellH);
    const qreal maxDx = cx * cellAspect;
    const qreal maxDy = cy;
    const qreal maxD = isDiamond ? (maxDx + maxDy) : std::sqrt(maxDx * maxDx + maxDy * maxDy);
    const qreal nineOverMax = maxD > 0.0 ? (9.0 / maxD) : 1.0;

    const bool idle = !m_frame.active;
    std::array<qreal, 10> eff = m_novaEffective;
    std::array<qreal, 10> blm = m_novaBloom;
    if (idle) {
        for (int i = 0; i < 10; ++i) {
            const qreal pulse = 0.24 + 0.18 * std::sin(m_shaderTime * 1.4 - i * 0.55);
            eff[static_cast<size_t>(i)] = qMax(eff[static_cast<size_t>(i)], pulse);
            blm[static_cast<size_t>(i)] = qMax(blm[static_cast<size_t>(i)], pulse * 0.85);
        }
    }

    const qreal dotW = qMax<qreal>(1.6, cellW * 0.24);
    const qreal dotH = qMax<qreal>(1.6, cellH * 0.15);
    const qreal padX = (cellW - 2.0 * dotW) / 3.0;
    const qreal padY = (cellH - 4.0 * dotH) / 5.0;

    for (int oy = 0; oy < rows; ++oy) {
        const qreal dy = std::abs(oy - cy);
        const int diry = (oy < cy) ? -1 : ((oy > cy) ? 1 : 0);
        const qreal cellTop = rect.top() + oy * cellH;
        for (int ox = 0; ox < cols; ++ox) {
            const qreal dx = std::abs(ox - cx) * cellAspect;
            const int dirx = (ox < cx) ? -1 : ((ox > cx) ? 1 : 0);
            const qreal d = isDiamond ? (dx + dy) : std::sqrt(dx * dx + dy * dy);
            const qreal pos = qBound<qreal>(0.0, d * nineOverMax, 9.0);
            const int lo = qMin(8, static_cast<int>(pos));
            const qreal frac = pos - lo;

            const qreal lvl = eff[static_cast<size_t>(lo)]
                              + (eff[static_cast<size_t>(lo + 1)] - eff[static_cast<size_t>(lo)]) * frac;
            const qreal dlvl = blm[static_cast<size_t>(lo)]
                               + (blm[static_cast<size_t>(lo + 1)] - blm[static_cast<size_t>(lo)]) * frac;

            if (dlvl < 0.08)
                continue;

            const int dots = qBound(0, static_cast<int>(dlvl * 8.0 + 0.45), 8);
            quint8 mask = 0;
            const auto &order = kNovaFillOrders[dirx + 1][diry + 1];
            const int count = (dirx == 0 && diry == 0) ? ((dots + 3) / 4) * 4
                              : ((dirx == 0 || diry == 0) ? ((dots + 1) / 2) * 2 : dots);
            for (int k = 0; k < qMin(8, count); ++k)
                mask |= order[k];
            if (mask == 0)
                continue;

            const qreal cellLeft = rect.left() + ox * cellW;
            const qreal ringT = pos / 9.0;
            QColor col = samplePalette(isAuto ? (1.0 - ringT * 0.85) : ringT, qMax<qreal>(0.0, lvl - 0.45));
            if (lvl >= 0.78)
                col = lerpColor(col, QColor(Qt::white), qBound<qreal>(0.25, (lvl - 0.78) * 3.0, 0.85));
            const qreal alpha = qBound<qreal>(0.18, 0.22 + lvl * 0.78, 1.0);

            if (isGlow && lvl > 0.58) {
                pushRect(m_verts, cellLeft - 1.0, cellTop - 1.0, cellW + 2.0, cellH + 2.0,
                         premultiplyWithAlpha(col, qBound<qreal>(0.08, (lvl - 0.55) * 0.35, 0.30)));
            }

            const Rgba dotRgba = premultiplyWithAlpha(col, alpha);
            for (int bit = 0; bit < 8; ++bit) {
                if (!(mask & (1u << bit)))
                    continue;
                const qreal dxPos = cellLeft + padX + kBrailleBitCol[bit] * (dotW + padX);
                const qreal dyPos = cellTop + padY + kBrailleBitRow[bit] * (dotH + padY);
                pushRect(m_verts, dxPos, dyPos, dotW, dotH, dotRgba);
            }
        }
    }
}

// Mode 8: GPU port of cliamp tubeamp.lua — 10 glowing vintage vacuum tubes + cached chassis labels.
void VisualizerItem::buildCliampTubeAmpGeometry(const QRectF &rect) {
    const bool useCustomPalette = (m_palette != QStringLiteral("classic"));
    const bool isGlow = (m_barStyle == QStringLiteral("glow"));
    const bool isLight = (m_background.lightness() > 140);

    const qreal marginX = qMin(rect.width() * 0.06, 48.0);
    const QRectF chassis = rect.adjusted(marginX, 12.0, -marginX, -12.0);
    const qreal tubeSlot = chassis.width() / 10.0;
    const qreal gap = qMax(8.0, tubeSlot * 0.20);
    const qreal tubeW = qMax(24.0, tubeSlot - gap);
    const qreal labelH = 22.0;
    const qreal vuH = 20.0;
    const qreal tubeTop = chassis.top() + 10.0;
    const qreal tubeBot = chassis.bottom() - labelH - vuH - 18.0;
    const qreal tubeH = qMax(60.0, tubeBot - tubeTop);
    const int innerRows = qBound(6, static_cast<int>(tubeH / 16.0), 16);
    const qreal rowH = tubeH / innerRows;

    const QColor chromeDim = isLight ? QColor("#64748b") : QColor("#52525b");
    const QColor chromeBright = isLight ? QColor("#334155") : QColor("#a1a1aa");
    const Rgba railCol = premultiply(chromeDim);
    pushRect(m_verts, chassis.left() - 11.0, tubeTop, 2.0, tubeBot + vuH + 10.0 - tubeTop, railCol);
    pushRect(m_verts, chassis.right() + 9.0, tubeTop, 2.0, tubeBot + vuH + 10.0 - tubeTop, railCol);

    const Rgba glassBg = premultiplyWithAlpha(m_background, 0.55);
    const Rgba glassRim = premultiply(chromeBright);
    const Rgba dimDot = premultiplyWithAlpha(chromeDim, 0.45);
    const qreal tubeRad = qMin(14.0, tubeW * 0.35);

    for (int i = 0; i < 10; ++i) {
        const qreal level = m_tenSmoothed[static_cast<size_t>(i)];
        const qreal peak = m_tenPeaks[static_cast<size_t>(i)];
        const bool hot = (level >= 0.78);
        const qreal x = chassis.left() + i * tubeSlot + gap * 0.5;
        const QRectF glass(x, tubeTop, tubeW, tubeH);

        // Warm ambient tube aura behind glass envelope
        const QColor tubeCol =
            useCustomPalette ? samplePalette(i / 9.0, level * 0.65) : tubeAmberColor(qMax(0.18, level), hot);
        if (level > 0.05 || isGlow) {
            QColor a0 = tubeCol;
            a0.setAlphaF(qBound<qreal>(0.06, (isGlow ? 0.28 : 0.16) * (0.3 + level), 0.42));
            pushRadialGlow(m_verts, glass.center().x(), glass.center().y(), tubeW * 0.95, tubeH * 0.65, a0, 20);
        }

        // Glass tube envelope
        pushRoundedRect(m_verts, x, tubeTop, tubeW, tubeH, tubeRad, glassBg);
        pushRoundedRectOutline(m_verts, x, tubeTop, tubeW, tubeH, tubeRad, 1.5, glassRim);

        // Filament rows inside tube (GPU stepped density bars matching ░▒▓█ + phosphor afterglow)
        const int peakRow = static_cast<int>(std::ceil(peak * innerRows + 0.001));
        const qreal filX = x + 6.0;
        const qreal filW = qMax(8.0, tubeW - 12.0);
        const int cells = qBound(2, static_cast<int>(filW / 8.0), 8);
        const qreal cellStep = filW / cells;

        for (int r = 1; r <= innerRows; ++r) {
            const qreal rowBot = static_cast<qreal>(r - 1) / innerRows;
            const qreal rowTop = static_cast<qreal>(r) / innerRows;
            qreal fill = 0.0;
            if (level >= rowTop)
                fill = 1.0;
            else if (level > rowBot)
                fill = (level - rowBot) / (rowTop - rowBot);

            const bool isAfterglow = (fill <= 0.0);
            const qreal density = isAfterglow ? 0.22 : fill;
            QColor filCol;
            qreal alpha = 1.0;
            if (isAfterglow) {
                filCol = useCustomPalette ? samplePalette(i / 9.0, 0.0) : tubeAmberColor(level * 0.18 + 0.06, false);
                alpha = 0.24;
            } else if (useCustomPalette) {
                filCol = samplePalette(i / 9.0, hot ? 0.85 : (rowTop * 0.5));
                if (hot)
                    filCol = lerpColor(filCol, QColor(Qt::white), 0.35);
            } else {
                const qreal hotAmt = hot ? qMin<qreal>(1.0, (level - 0.78) / 0.22 + rowTop * 0.4) : level;
                filCol = tubeAmberColor(hotAmt, hot);
            }

            const qreal ry = tubeBot - r * rowH + 3.0;
            const qreal rh = qMax(3.0, rowH - 5.0);
            const qreal fillFrac = density >= 0.85 ? 1.0 : (density >= 0.55 ? 0.72 : (density >= 0.25 ? 0.45 : 0.26));
            const Rgba filRgba = premultiplyWithAlpha(filCol, alpha * (0.45 + 0.55 * fillFrac));

            if (fillFrac >= 0.99) {
                pushRoundedRect(m_verts, filX, ry, filW, rh, 1.5, filRgba);
            } else {
                const qreal segW = qMax(1.8, cellStep * fillFrac);
                for (int c = 0; c < cells; ++c)
                    pushRect(m_verts, filX + c * cellStep + (cellStep - segW) * 0.5, ry, segW, rh, filRgba);
            }

            if (m_peakCaps && peakRow == r && peak > 0.05 && m_tenPeakAge[static_cast<size_t>(i)] <= 34) {
                const Rgba pkCol = premultiply(hot ? QColor("#ff2a2a") : QColor("#fde047"));
                pushEllipse(m_verts, glass.center().x(), ry + rh * 0.5, 3.2, 3.2, pkCol, 8);
            }
        }

        // VU meter bar below tube
        const QRectF vuRect(x, tubeBot + 8.0, tubeW, vuH);
        const int vuSegs = qBound(4, static_cast<int>((tubeW - 8.0) / 7.0), 8);
        const int vuLit = static_cast<int>(level * vuSegs + 0.5);
        const qreal segW = (vuRect.width() - 6.0) / vuSegs;
        for (int s = 0; s < vuSegs; ++s) {
            const qreal sx = vuRect.left() + 3.0 + s * segW;
            const qreal sw = qMax(2.0, segW - 2.5);
            if (s < vuLit) {
                const qreal segLvl = static_cast<qreal>(s) / qMax(1, vuSegs - 1);
                const QColor sc = useCustomPalette ? samplePalette(i / 9.0, segLvl * 0.5)
                                                   : tubeAmberColor(segLvl, hot && segLvl > 0.7);
                pushRoundedRect(m_verts, sx, vuRect.center().y() - 2.5, sw, 5.0, 1.5, premultiply(sc));
            } else {
                pushEllipse(m_verts, sx + sw * 0.5, vuRect.center().y(), 1.3, 1.3, dimDot, 6);
            }
        }
    }
}

// Mode 9: GPU port of cliamp nightrider.lua — K.I.T.T. voice box + ping-pong idle scanner.
void VisualizerItem::buildCliampNightriderGeometry(const QRectF &rect) {
    const int cols = qBound(29, static_cast<int>(rect.width() / 14.0), 75);
    const int rows = qBound(11, static_cast<int>(rect.height() / 19.0), 31);
    const qreal cellW = rect.width() / cols;
    const qreal cellH = rect.height() / rows;
    const int midX = cols / 2;
    const int midY = rows / 2;
    const bool useCustomPalette = (m_palette != QStringLiteral("classic"));
    const bool isGlow = (m_barStyle == QStringLiteral("glow"));

    std::array<qreal, 10> bands{};
    computeTenBands(bands);
    qreal peak = 0.0;
    for (qreal v : bands)
        peak = qMax(peak, v);
    const bool idle = (m_silentFrames >= 18) || !m_frame.active;

    const qreal blockW = qMax(3.0, cellW * 0.62);
    const qreal blockH = qMax(3.0, cellH * 0.66);
    const qreal dotR = qMax(1.4, qMin(cellW, cellH) * 0.14);

    auto drawColumn = [&](int c, int height, const QColor &col) {
        const Rgba solid = premultiply(col);
        const Rgba halo = premultiplyWithAlpha(col, 0.24);
        const qreal cellX = rect.left() + c * cellW;
        for (int h = 0; h <= height; ++h) {
            const bool isBlock = (h % 3 == 0);
            auto drawAt = [&](int r) {
                if (r < 0 || r >= rows)
                    return;
                const qreal cellY = rect.top() + r * cellH;
                if (isBlock) {
                    if (isGlow)
                        pushRect(m_verts, cellX - 1.0, cellY - 1.0, cellW + 2.0, cellH + 2.0, halo);
                    pushRoundedRect(m_verts, cellX + (cellW - blockW) * 0.5, cellY + (cellH - blockH) * 0.5,
                                    blockW, blockH, 1.5, solid);
                } else {
                    pushRect(m_verts, cellX + cellW * 0.5 - dotR, cellY + cellH * 0.5 - dotR,
                             dotR * 2.0, dotR * 2.0, solid);
                }
            };
            drawAt(midY + h);
            if (h > 0)
                drawAt(midY - h);
        }
    };

    if (idle) {
        const qreal tri = m_nightriderPhase < 1.0 ? m_nightriderPhase : (2.0 - m_nightriderPhase);
        const qreal sweepX = tri * (cols - 1);
        const qreal reach = qMax<qreal>(1.0, cols * 0.40);
        for (int c = 0; c < cols; ++c) {
            if (std::abs(c - midX) % 2 != 0)
                continue;
            const qreal prox = qMax<qreal>(0.0, 1.0 - std::abs(c - sweepX) / reach);
            const int gradIdx = qBound(0, static_cast<int>(prox * 3.0 + 0.5), 3);
            const QColor col = useCustomPalette ? samplePalette(prox, prox * 0.5) : kittColor(gradIdx);
            const int h = static_cast<int>((rows * 0.5) * (0.24 + 0.56 * prox));
            drawColumn(c, h, col);
        }
    } else {
        const int expansion = static_cast<int>(qMin<qreal>(1.0, peak) * (cols * 0.5));
        for (int c = 0; c < cols; ++c) {
            const int dist = std::abs(c - midX);
            if (dist % 2 != 0 || dist > expansion)
                continue;
            const int bandIdx = qBound(0, static_cast<int>((static_cast<qreal>(dist) / (cols * 0.5)) * 10.0), 9);
            const qreal val = qMin<qreal>(1.0, bands[static_cast<size_t>(bandIdx)]);
            const int h = static_cast<int>(val * (rows * 0.5) * 0.92);
            const qreal ratio = expansion > 0 ? static_cast<qreal>(dist) / expansion : 0.0;
            const int gradIdx = qBound(0, 3 - static_cast<int>(ratio * 3.0), 3);
            const QColor col = useCustomPalette ? samplePalette(1.0 - ratio, val * 0.5) : kittColor(gradIdx);
            drawColumn(c, h, col);
        }
    }
}

// Mode 10: GPU port of cliamp led-burst.lua — 10-band stereo LED matrix bursting outward.
void VisualizerItem::buildCliampLedBurstGeometry(const QRectF &rect) {
    constexpr int kRows = 10;
    const bool useCustomPalette = (m_palette != QStringLiteral("classic"));
    const bool isGlow = (m_barStyle == QStringLiteral("glow"));

    const qreal marginX = qMin(rect.width() * 0.05, 42.0);
    const QRectF board = rect.adjusted(marginX, 16.0, -marginX, -16.0);
    const qreal rowH = board.height() / kRows;
    const qreal centerX = board.center().x();
    const qreal halfW = board.width() * 0.5 - 14.0;
    const int nLeds = qBound(8, static_cast<int>(halfW / 18.0), 26);
    const qreal ledStep = halfW / nLeds;
    const qreal ledSize = qMin(rowH * 0.56, ledStep * 0.64);

    const QColor divCol = useCustomPalette ? samplePalette(0.85, 0.4) : QColor("#ef4444");
    pushRect(m_verts, centerX - 1.1, board.top() + 4.0, 2.2, board.height() - 8.0, premultiply(divCol));

    const Rgba dimDot = premultiply(m_background.lightness() > 140 ? QColor(0, 0, 0, 35) : QColor(255, 255, 255, 34));

    for (int r = 0; r < kRows; ++r) {
        const qreal level = m_tenSmoothed[static_cast<size_t>(r)];
        const qreal pk = m_tenPeaks[static_cast<size_t>(r)];
        const int lit = static_cast<int>(level * nLeds + 0.5);
        const int pkCell = static_cast<int>(pk * nLeds + 0.5);
        const qreal cy = board.top() + (r + 0.5) * rowH;

        for (int i = 1; i <= nLeds; ++i) {
            const qreal d = static_cast<qreal>(i - 1) / static_cast<qreal>(qMax(1, nLeds - 1));
            const bool on = (i <= lit);
            const bool isPeak = m_peakCaps && (i == pkCell) && (pkCell > lit) && (pkCell > 0);
            const qreal xLeft = centerX - 10.0 - (i - 0.5) * ledStep;
            const qreal xRight = centerX + 10.0 + (i - 0.5) * ledStep;

            if (on || isPeak) {
                QColor col = useCustomPalette ? samplePalette(d, isPeak ? 0.8 : 0.25) : ledTierColor(d);
                if (isPeak)
                    col = lerpColor(col, QColor(Qt::white), 0.45);
                const Rgba solid = premultiply(col);
                const Rgba halo = premultiplyWithAlpha(col, 0.28);
                auto drawCell = [&](qreal cx) {
                    if (isGlow)
                        pushRoundedRect(m_verts, cx - ledSize * 0.65, cy - ledSize * 0.65,
                                        ledSize * 1.3, ledSize * 1.3, 3.0, halo);
                    pushRoundedRect(m_verts, cx - ledSize * 0.5, cy - ledSize * 0.5, ledSize, ledSize, 2.0, solid);
                };
                drawCell(xLeft);
                drawCell(xRight);
            } else {
                pushEllipse(m_verts, xLeft, cy, 1.8, 1.8, dimDot, 6);
                pushEllipse(m_verts, xRight, cy, 1.8, 1.8, dimDot, 6);
            }
        }
    }
}

// Mode 2: Real zero-crossing PCM phosphor-trail Oscilloscope
void VisualizerItem::buildOscilloscopeGeometry(const QRectF &rect, bool fullHeight) {
    constexpr int kPts = AudioAnalysisFrame::kWaveformPoints;
    const qreal midY = rect.center().y();
    const qreal amp = rect.height() * (fullHeight ? 0.42 : 0.44);
    const QColor lead = samplePalette(0.5, 0.0);

    pushRect(m_verts, rect.left(), midY - 0.5, rect.width(), 1.0, premultiplyWithAlpha(lead, 0.18));

    const QColor g0 = samplePalette(0.05, 0.2);
    const QColor g1 = samplePalette(0.50, 0.3);
    const QColor g2 = samplePalette(0.95, 0.2);

    auto drawTrace = [&](const std::array<float, kPts> &wave, qreal alpha, qreal widthPx, bool gradient) {
        const Rgba flatCol = premultiplyWithAlpha(lead, alpha);
        qreal prevX = 0.0, prevY = 0.0;
        Rgba prevCol = flatCol;
        for (int i = 0; i < kPts; ++i) {
            const qreal frac = static_cast<qreal>(i) / (kPts - 1);
            const qreal x = rect.left() + rect.width() * frac;
            const qreal sample =
                qBound<qreal>(-1.0, static_cast<qreal>(wave[static_cast<size_t>(i)]) * m_sensitivity, 1.0);
            const qreal y = midY - sample * amp;
            const Rgba col = gradient ? premultiplyWithAlpha(threeStop(g0, g1, g2, frac), alpha) : flatCol;
            if (i > 0)
                pushLine(m_verts, prevX, prevY, x, y, widthPx, prevCol, col, false);
            prevX = x;
            prevY = y;
            prevCol = col;
        }
    };

    const bool isGlow = (m_barStyle == QStringLiteral("glow"));
    const size_t total = m_history.size();
    for (size_t i = 0; i < total; ++i) {
        const bool newest = (i + 1 == total);
        const qreal age = static_cast<qreal>(i + 1) / static_cast<qreal>(qMax<size_t>(1, total));
        if (newest) {
            drawTrace(m_history[i], isGlow ? 0.42 : 0.28, fullHeight ? (isGlow ? 9.0 : 6.0) : 4.5, true);
            drawTrace(m_history[i], 0.98, fullHeight ? 2.6 : 2.0, true);
        } else {
            drawTrace(m_history[i], age * 0.22, fullHeight ? 1.5 : 1.1, false);
        }
    }

    if (m_history.empty())
        drawTrace(m_frame.waveform, 0.5, 1.6, true);
}

// Whisper-subtle, center-symmetrical live spectrum ribbon for bottom player bar & mini-player.
void VisualizerItem::buildMiniRibbonGeometry(const QRectF &rect) {
    const int bars = qBound(24, static_cast<int>(rect.width() / 11.0), 64);
    const qreal slot = rect.width() / static_cast<qreal>(bars);
    const qreal barW = qMax<qreal>(2.0, slot * 0.52);
    const qreal half = static_cast<qreal>(bars - 1) * 0.5;
    const qreal barRad = qMin<qreal>(barW * 0.45, 2.5);

    for (int i = 0; i < bars; ++i) {
        const qreal dist = half > 0.0 ? std::abs(static_cast<qreal>(i) - half) / half : 0.0;
        const int srcIdx = qBound(0, static_cast<int>(dist * (AudioAnalysisFrame::kSpectrumBands - 1)),
                                  AudioAnalysisFrame::kSpectrumBands - 1);
        const qreal raw =
            qBound<qreal>(0.0, static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(srcIdx)]) * m_sensitivity, 1.0);
        const qreal edgeFade = 0.25 + 0.75 * std::cos(dist * 1.38);
        const qreal level = qBound<qreal>(0.04, raw * edgeFade, 1.0);
        const qreal barH = qMax<qreal>(2.0, level * (rect.height() - 2.0));
        const qreal x = rect.left() + i * slot + (slot - barW) * 0.5;
        const qreal y = rect.bottom() - barH;

        QColor top = samplePalette(dist * 0.85, level * 0.35);
        top.setAlphaF(0.92 * edgeFade);
        QColor bot = top;
        bot.setAlphaF(0.14 * edgeFade);
        pushVGradRoundedRect(m_verts, x, y, barW, barH, barRad, top, bot);
    }
}
