# Overlay a boxplot layer

Adds `geom_boxplot` on top of existing layers (e.g. violin, jitter).
Outliers are suppressed by default.

## Usage

``` r
fmt_boxplot(plot, boxplot.args = list(), inherit.aes = TRUE)
```

## Arguments

- plot:

  A ggplot, patchwork, or list of ggplots.

- boxplot.args:

  Named list with unique, non-empty names, or `NULL`, of arguments
  passed to
  [`ggplot2::geom_boxplot`](https://ggplot2.tidyverse.org/reference/geom_boxplot.html).
  Defaults include `width = 0.3`, `alpha = 0.2`, `na.rm = TRUE` and
  `outlier.shape = NA`. Defaults apply only to omitted arguments.
  Explicit values, including `NULL`, retain native ggplot2 behaviour and
  validation. A supplied `mapping` must be created by
  [`ggplot2::aes()`](https://ggplot2.tidyverse.org/reference/aes.html).
  Supplied position objects and their inherited settings are copied
  separately for each plot leaf. Names are matched exactly. Unrecognized
  arguments follow the native validation and warnings of
  [`ggplot2::geom_boxplot()`](https://ggplot2.tidyverse.org/reference/geom_boxplot.html).

- inherit.aes:

  A single `TRUE` or `FALSE`: whether to inherit aesthetics from the
  parent plot. Takes precedence over the same argument inside
  `boxplot.args`.

## Value

Same type as input.

## Details

With `inherit.aes = FALSE`, explicit `data` and `mapping` in
`boxplot.args` are retained. Missing data and position mappings follow
sources used by existing layers. Parent settings are tried first when a
non-blank eligible layer inherits its data and position mappings
unchanged; otherwise eligible layers are tried before the parent.
Explicit data do not change this mapping-source order. Empty automatic
data frames are skipped; explicit empty data are retained. Mappings
without a data frame follow native build-time evaluation, allowing
position vectors defined in the mapping environment. The first source
with a position mapping is used, including single-axis sources; later
two-axis layers do not take priority. Only x and y mappings are copied
automatically; other mappings must be supplied explicitly. Automatic
positions omit computed-statistic and after-scale mappings. Staged
source mappings use their raw-data expression, including stages nested
inside other expressions. Explicit boxplot mappings retain all
evaluation stages. Explicit `x = NULL` or `y = NULL` mappings remain
cleared. Scalar fixed x or y positions in source layers are also
supplied as constant mappings before computing statistics. Explicit
boxplot position arguments and mappings take precedence; fixed position
vectors are not copied. Automatic layer lookup skips text, label,
segment, curve and reference-line geoms. Supply explicit data and
mappings to use such sources. Blank layers are tried after other
eligible layers and remain available as fallback sources. Point
annotations share the same geom as sample points; supply explicit data
and mappings when their source order is ambiguous. For
`stat = "identity"` or
[`ggplot2::StatIdentity`](https://ggplot2.tidyverse.org/reference/Stat.html),
an explicit mapping is passed unchanged, without adding raw-data
position mappings. Without an explicit mapping, the first source whose
mappings and explicit fixed summary arguments provide a complete
vertical or horizontal summary is used. Its group mapping is retained
when present. Notch boundaries and relative widths are also copied when
`notch = TRUE` and `varwidth = TRUE`, respectively. Source outlier
mappings are copied when `outlier.shape` is supplied explicitly, unless
`outliers = FALSE` disables them. An unresolved source raises an error
without restoring aesthetic inheritance. Data functions and formulas are
evaluated only during normal plot building. Nested patchworks are
traversed recursively while preserving layouts, annotations and
plot-list names. Spacers, guide areas, wrapped grobs and inset overlays
are skipped.

## See also

Other plot formatting:
[`fmt_axis()`](https://hui950319.github.io/UtilsR/reference/fmt_axis.md),
[`fmt_axisText()`](https://hui950319.github.io/UtilsR/reference/fmt_axisText.md),
[`fmt_axisTile()`](https://hui950319.github.io/UtilsR/reference/fmt_axisTile.md),
[`fmt_bg()`](https://hui950319.github.io/UtilsR/reference/fmt_bg.md),
[`fmt_com()`](https://hui950319.github.io/UtilsR/reference/fmt_com.md),
[`fmt_expand()`](https://hui950319.github.io/UtilsR/reference/fmt_expand.md),
[`fmt_flatten()`](https://hui950319.github.io/UtilsR/reference/fmt_flatten.md),
[`fmt_frame()`](https://hui950319.github.io/UtilsR/reference/fmt_frame.md),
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
p <- ggplot(iris, aes(Species, Sepal.Length)) + geom_violin()
fmt_boxplot(p)

fmt_boxplot(p, boxplot.args = list(width = 0.2, alpha = 0.5))

```
