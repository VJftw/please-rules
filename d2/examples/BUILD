subinclude("///d2//build_defs:d2")

d2_diagram(
    name = "hello_svg",
    src = "hello.d2",
)

d2_diagram(
    name = "hello_png",
    src = "hello.d2",
    format = "png",
)

d2_diagram(
    name = "hello_pdf",
    src = "hello.d2",
    format = "pdf",
)

d2_diagram(
    name = "hello_txt",
    src = "hello.d2",
    format = "txt",
)

# Imports shared/classes.d2, which itself imports shared/colors.d2 - only
# //shared:classes needs listing, as a d2_library's deps are exported.
d2_diagram(
    name = "architecture_svg",
    src = "architecture.d2",
    layout = "elk",
    sketch = True,
    theme = "Terminal",
    deps = ["//shared:classes"],
)

# A d2_library works in srcs too - checking its own files and its deps'.
d2_fmt_test(
    name = "fmt_test",
    srcs = [
        "architecture.d2",
        "hello.d2",
        "//shared:classes",
    ],
)

gentest(
    name = "hello_svg_test",
    data = [":hello_svg"],
    no_test_output = True,
    test_cmd = "grep -q '<svg' $DATA && grep -q 'Hello' $DATA",
)

gentest(
    name = "hello_png_test",
    data = [":hello_png"],
    no_test_output = True,
    test_cmd = "head -c 8 $DATA | grep -q PNG",
)

gentest(
    name = "hello_pdf_test",
    data = [":hello_pdf"],
    no_test_output = True,
    test_cmd = "head -c 5 $DATA | grep -q '%PDF-'",
)

gentest(
    name = "hello_txt_test",
    data = [":hello_txt"],
    no_test_output = True,
    test_cmd = "grep -q 'client' $DATA && grep -q 'Hello' $DATA",
)

# The fills come from shared/colors.d2, which is only reachable via
# shared/classes.d2.
gentest(
    name = "architecture_svg_test",
    data = [":architecture_svg"],
    no_test_output = True,
    test_cmd = "grep -q 'E3F2FD' $DATA && grep -q 'FFF3E0' $DATA",
)
