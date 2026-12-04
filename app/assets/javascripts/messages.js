// Browser-local presentation only: the <time datetime> attribute retains the original instant.
function localizeMessageTimes(root = document) {
  const locale = document.documentElement.lang || undefined;
  const formatter = new Intl.DateTimeFormat(locale, {
    year: "numeric", month: "short", day: "numeric",
    hour: "numeric", minute: "2-digit", timeZoneName: "short"
  });

  root.querySelectorAll("time[data-message-local-time]").forEach(function (element) {
    const instant = new Date(element.dateTime);
    if (!Number.isNaN(instant.getTime())) {
      element.textContent = formatter.format(instant);
      element.title = instant.toISOString();
    }
  });
}

$(function () {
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
      event.preventDefault(); // NB: prevent Turbo from morhping/removing this element
      $(event.target).fadeOut(800, "linear", function () {
        $(this).remove();
      });
    }
  });
});
