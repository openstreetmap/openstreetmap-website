$(function () {
  const selectPageCheckboxSelector = "#select_page";
  const individualCheckboxesSelector = ".notification-mark-as-read";

  function selectPageCheckbox() {
    return $(selectPageCheckboxSelector);
  }

  function individualCheckboxes() {
    return $(individualCheckboxesSelector);
  }

  $(document).on("turbo:load", function () {
    selectPageCheckbox().prop("checked", false);
    selectPageCheckbox().prop("indeterminate", false);
  });

  // Opening a notification marks it read, so don't show a stale copy
  // of this list restored from the back/forward cache
  $(window).on("pageshow", function (evt) {
    if (evt.originalEvent.persisted) {
      location.reload();
    }
  });

  $(document).on("change", individualCheckboxesSelector, function () {
    if (allInPageSelected()) {
      selectPageCheckbox().prop("checked", true);
      selectPageCheckbox().prop("indeterminate", false);
    } else if (anyInPageSelected()) {
      selectPageCheckbox().prop("checked", false);
      selectPageCheckbox().prop("indeterminate", true);
    } else {
      selectPageCheckbox().prop("checked", false);
      selectPageCheckbox().prop("indeterminate", false);
    }
  });

  $(document).on("change", selectPageCheckboxSelector, function (evt) {
    if (evt.target.checked) {
      individualCheckboxes().prop("checked", true);
    } else {
      individualCheckboxes().prop("checked", false);
    }
  });

  function allInPageSelected() {
    return individualCheckboxes().get().every(el => el.checked);
  }

  function anyInPageSelected() {
    return individualCheckboxes().get().some(el => el.checked);
  }
});
