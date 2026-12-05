// Wrong habit: one @link per library. A declaration takes @link once; list every library in it.
// error: Repeat of attribute '@link' here.
module m @link("CoreText.framework") @link("CoreFoundation.framework");
