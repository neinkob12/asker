// Feste Teile aller Ladenmodelle: ein Material je Quelle (Klasse ShopModels, docs/laeden-innen.md).
// Ohne TIME im vertex(): Sonst gälten alle Stücke als bewegt und jede Lampe mit Schatten zeichnete sie in jedem Bild neu.
shader_type spatial;
render_mode cull_back;

#include "shop_model_fest.gdshaderinc"
