# Built-in Palette Collection

A named list of 278 colour palettes from RColorBrewer, ggsci, viridis,
rcartocolor, nord, dichromat, pals, colorspace, and UtilsR built-in.
Each element is a character vector of hex colours with a `"type"`
attribute (`"discrete"` or `"continuous"`).

## Format

A named list of 278 character vectors.

## Details

The UtilsR built-in palettes include eighteen fixed 11-colour diverging
palettes of type `"continuous"`. Each runs from its cool end to its warm
end with a near-white sixth colour; RColorBrewer's diverging palettes
start at the warm end instead. Their sources:

- `Vik`, `Cork`, `Purple-Brown`, `Green-Brown`:

  `colorspace::diverging_hcl(11, "<name>")`; `Vik` and `Cork` are HCL
  approximations of Crameri's scientific colour maps.

- `teal_pink`, `purple_gold`, `green_orange`:

  `pal_get(pal_heat$<name>, n = 11)`, from the
  [`pal_heat`](https://hui950319.github.io/UtilsR/reference/pal_heat.md)
  gradients of the same names.

- `nejm_div`, `jama_div`, `npg_teal_div`:

  two ggsci journal colours `a` and `b` spread over
  `grDevices::colorRampPalette(c(colorspace::darken(a, 0.45), a, "#F7F7F7", b, colorspace::darken(b, 0.45)), space = "Lab")(11)`:
  NEJM `"#0072B5"` and `"#BC3C29"`, JAMA `"#00A1D5"` and `"#DF8F44"`,
  NPG `"#00A087"` and `"#E64B35"`.

- `blue_amber`, `blue_burgundy`:

  hand-picked single-hue ramps joined over `"#F7F7F7"`: the same blue
  side with an amber or a burgundy side.

- `blue_terracotta`, `indigo_coral`, `jade_indigo`, `slate_gold`,
  `navy_ochre`, `blue_jade`:

  two hues on one HCL lightness ladder (28, 42, 56, 78, 92) joined over
  `"#F7F7F7"`; colours 3 and 9 keep a contrast of at least 3 with white
  and stay apart under red-green colour blindness.

## Examples

``` r
length(palette_list)
#> [1] 278
names(palette_list)[1:10]
#>  [1] "BrBG"     "PiYG"     "PRGn"     "PuOr"     "RdBu"     "RdGy"    
#>  [7] "RdYlBu"   "RdYlGn"   "Spectral" "Accent"  
pal_get("Vik")
#>  [1] "#002E60" "#005488" "#2D7CAD" "#7CA4C9" "#B8CCE3" "#F1F1F1" "#DBC7B1"
#>  [8] "#BB9B70" "#966F1E" "#6C4500" "#3E2000"
pal_get("nejm_div", reverse = TRUE)
#>  [1] "#6B1F15" "#8A2A1D" "#AB3625" "#CE644E" "#E9AD9F" "#F7F7F7" "#AABFDC"
#>  [8] "#558AC2" "#0167A4" "#025285" "#023F66"
```
