(function () {
  /*
   * When the text in an edit pane is changed, clear the contents of
   * the associated preview pne so that it will be regenerated when
   * the user next switches to it.
   */
  $(document).on("change", ".richtext_container textarea", function () {
    const container = $(this).closest(".richtext_container");
    const preview = container.find(".tab-pane[id$='_preview']");

    preview.children(".richtext_placeholder").attr("hidden", true).removeClass("delayed-fade-in");
    preview.children(".richtext").empty();
  });

  /*
   * Install a handler to set the minimum preview pane height
   * when switching away from an edit pane
   */
  $(document).on("hide.bs.tab", ".richtext_container button[data-bs-target$='_edit']", function () {
    const container = $(this).closest(".richtext_container");
    const editor = container.find("textarea");
    const preview = container.find(".tab-pane[id$='_preview']");
    const minHeight = editor.outerHeight() - preview.outerHeight() + preview.height();

    preview.css("min-height", minHeight + "px");
  });

  /*
   * Install a handler to switch to preview mode
   */
  $(document).on("show.bs.tab", ".richtext_container button[data-bs-target$='_preview']", function () {
    const container = $(this).closest(".richtext_container");
    const editor = container.find("textarea");
    const preview = container.find(".tab-pane[id$='_preview']");

    if (preview.children(".richtext").contents().length === 0) {
      preview.children(".richtext_placeholder").removeAttr("hidden").addClass("delayed-fade-in");

      const controller = new AbortController();
      preview.data("previewController", controller);

      fetch(editor.data("previewUrl"), {
        method: "POST",
        body: new URLSearchParams({ text: editor.val(), ...OSM.csrf }),
        signal: controller.signal
      })
        .then(r => r.text())
        .then(html => {
          preview.children(".richtext").html(html);
          preview.children(".richtext_placeholder").attr("hidden", true).removeClass("delayed-fade-in");
        })
        .catch(error => {
          if (error.name !== "AbortError") throw error;
        });
    }
  });

  /*
   * Install a handler to cancel any preview request still in
   * progress when switching away from a preview pane
   */
  $(document).on("hide.bs.tab", ".richtext_container button[data-bs-target$='_preview']", function () {
    const container = $(this).closest(".richtext_container");
    const preview = container.find(".tab-pane[id$='_preview']");

    preview.data("previewController")?.abort();
  });

  $(window).on("resize", updateHelp);

  $(document).on("turbo:load", function () {
    $(".richtext_container textarea").on("invalid", invalidTextareaListener);
    updateHelp();
  });

  function invalidTextareaListener() {
    const container = $(this).closest(".richtext_container");

    container.find("button[data-bs-target$='_edit']").tab("show");
  }

  function updateHelp() {
    $(".richtext_container .richtext_help_sidebar:not(:visible):not(:empty)").each(function () {
      const container = $(this).closest(".richtext_container");
      $(this).children().appendTo(container.find(".tab-pane[id$='_help']"));
    });
    $(".richtext_container .richtext_help_sidebar:visible:empty").each(function () {
      const container = $(this).closest(".richtext_container");
      container.find(".tab-pane[id$='_help']").children().appendTo($(this));
      if (container.find("button[data-bs-target$='_help'].active").length) {
        container.find("button[data-bs-target$='_edit']").tab("show");
      }
    });
    // Bootstrap's arrow key navigation skips disabled tabs but not hidden ones
    $(".richtext_container button[data-bs-target$='_help']").each(function () {
      $(this).prop("disabled", !$(this).is(":visible"));
    });
  }
}());
