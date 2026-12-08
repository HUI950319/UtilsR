# Draw panel frames, strips and axis ticks with one line width

Gives every panel frame, strip border and axis tick of a plot the width
the panel frame shows. A panel clips its frame to the inner half, so a
strip framed alike stacks two inner halves where it meets the panel, an
edge twice as wide as the outer ones, and ticks of the frame's nominal
width come out twice as wide as the frame looks.

## Usage

``` r
fmt_frame(plot)
```

## Arguments

- plot:

  A ggplot, patchwork, or list of these.

## Value

Same type as input.

## Details

Each ggplot leaf is changed as follows, and left as it is when its theme
draws no `panel.border`:

- Strips lose the side against their panel, so the panel's own edge is
  the one line there; the other sides take the frame's width and colour.
  Strips stay clipped, as the panel does. Fills, including the per-strip
  fills of ggh4x themed and nested strips, are kept. With
  `strip.placement = "outside"` strips keep all four sides.

- Axis ticks take the width the frame shows, its colour and butt ends,
  so they stop at the frame. Blank ticks stay blank.

- A panel drawn with `coord_cartesian(clip = "off")` shows its frame
  whole: frame and strips are then drawn at that width with square
  corners, unclipped, and their shared edges coincide.

Call it last, after
[`fmt_strip()`](https://hui950319.github.io/UtilsR/reference/fmt_strip.md):
a strip that function adds afterwards to an unfaceted plot brings its
own full box, which a second `fmt_frame()` turns back into the frame's
sides.

Needs ggplot2 4.0 or later; with an older ggplot2 the plot is returned
unchanged.

## See also

Other plot formatting:
[`fmt_axis()`](https://hui950319.github.io/UtilsR/reference/fmt_axis.md),
[`fmt_axisText()`](https://hui950319.github.io/UtilsR/reference/fmt_axisText.md),
[`fmt_axisTile()`](https://hui950319.github.io/UtilsR/reference/fmt_axisTile.md),
[`fmt_bg()`](https://hui950319.github.io/UtilsR/reference/fmt_bg.md),
[`fmt_boxplot()`](https://hui950319.github.io/UtilsR/reference/fmt_boxplot.md),
[`fmt_com()`](https://hui950319.github.io/UtilsR/reference/fmt_com.md),
[`fmt_expand()`](https://hui950319.github.io/UtilsR/reference/fmt_expand.md),
[`fmt_flatten()`](https://hui950319.github.io/UtilsR/reference/fmt_flatten.md),
[`fmt_his()`](https://hui950319.github.io/UtilsR/reference/fmt_his.md),
[`fmt_legend()`](https://hui950319.github.io/UtilsR/reference/fmt_legend.md),
[`fmt_panel()`](https://hui950319.github.io/UtilsR/reference/fmt_panel.md),
[`fmt_plot()`](https://hui950319.github.io/UtilsR/reference/fmt_plot.md),
[`fmt_plot_base()`](https://hui950319.github.io/UtilsR/reference/fmt_plot_base.md),
[`fmt_point()`](https://hui950319.github.io/UtilsR/reference/fmt_point.md),
[`fmt_raster()`](https://hui950319.github.io/UtilsR/reference/fmt_raster.md),
[`fmt_ref()`](https://hui950319.github.io/UtilsR/reference/fmt_ref.md),
[`fmt_scale()`](https://hui950319.github.io/UtilsR/reference/fmt_scale.md),
[`fmt_strip()`](https://hui950319.github.io/UtilsR/reference/fmt_strip.md),
[`fmt_strip2()`](https://hui950319.github.io/UtilsR/reference/fmt_strip2.md),
[`fmt_tag()`](https://hui950319.github.io/UtilsR/reference/fmt_tag.md),
[`fmt_text()`](https://hui950319.github.io/UtilsR/reference/fmt_text.md)

## Examples

``` r
library(ggplot2)
d <- data.frame(x = rep(1:10, 2), y = rnorm(20), g = rep(c("A", "B"), each = 10))
p <- ggplot(d, aes(x, y)) + geom_point() + facet_wrap(~g) + theme_my()
fmt_frame(p)

```
