# Loads the plugin from the local checkout that contains this example repo, as
# `new_local_repository` would, except that doesn't support `plugin = True`.
subrepo(
    name = "hugo",
    path = "..",
    plugin = True,
)

# The plantuml and d2 plugins, for the slides example's diagrams - also from
# this checkout.
subrepo(
    name = "plantuml",
    path = "../../plantuml",
    plugin = True,
)

subrepo(
    name = "d2",
    path = "../../d2",
    plugin = True,
)
