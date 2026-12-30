
$(function () {
  // Browser-local presentation only: preserve the original timestamp.
  function localizeMessageTimes(root = document) {
    const locale = document.documentElement.lang || "en";
    const formatter = new Intl.DateTimeFormat(locale, {
      // Explicitly use the browser's local timezone.
      timeZone: Intl.DateTimeFormat().resolvedOptions().timeZone,
      year: "numeric",
      month: "short",
      day: "numeric",
      hour: "numeric",
      minute: "2-digit",
      timeZoneName: "short"
    });

    root.querySelectorAll("time[data-message-local-time]").forEach(function (element) {
      const instant = new Date(element.dateTime);

      if (!Number.isNaN(instant.getTime())) {
        element.textContent = formatter.format(instant);
        element.title = instant.toISOString();
      }
    });
  }

  localizeMessageTimes();

  $(".messages-table .destroy-message").on("turbo:submit-end", function (event) {
    if (event.detail.success) {
      event.target.dataset.isDestroyed = true;
    }
  });

  $(document).on("turbo:frame-load turbo:render", function () {
    localizeMessageTimes();
  });

  $(".messages-table tbody tr").on("turbo:before-morph-element", function (event) {
    if ($(event.target).find("[data-is-destroyed]").length > 0) {
      event.preventDefault(); // NB: prevent Turbo from morphing/removing this element
      $(event.target).fadeOut(800, "linear", function () {
        $(this).remove();
      });
    }
  });
});
