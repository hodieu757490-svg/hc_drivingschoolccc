(() => {
  "use strict";

  const params = new URLSearchParams(window.location.search);
  const previewMode = params.has("preview");
  const resourceName = typeof window.GetParentResourceName === "function"
    ? window.GetParentResourceName()
    : "hc_drivingschool";

  const state = {
    open: false,
    data: null,
    view: "menu",
    theory: null,
    question: 0,
    answers: {},
    busy: false,
    confirmAction: null,
    timer: null,
    toast: null,
    clockOffsetSeconds: 0,
    practicalHudVisible: false,
  };

  const el = {
    app: document.getElementById("dmv-app"),
    panel: document.querySelector(".dmv-panel"),
    screen: document.getElementById("screen"),
    close: document.getElementById("close-button"),
    shade: document.getElementById("world-shade"),
    footerNote: document.getElementById("footer-note"),
    laneStatus: document.getElementById("lane-status"),
    confirm: document.getElementById("confirm-layer"),
    confirmKicker: document.getElementById("confirm-kicker"),
    confirmTitle: document.getElementById("confirm-title"),
    confirmSubtitle: document.getElementById("confirm-subtitle"),
    confirmFeeLabel: document.getElementById("confirm-fee-label"),
    confirmPrice: document.getElementById("confirm-price"),
    confirmCancel: document.getElementById("confirm-cancel"),
    confirmAccept: document.getElementById("confirm-accept"),
    hud: document.getElementById("practical-hud"),
    examScore: document.getElementById("exam-score"),
    examClass: document.getElementById("exam-class"),
    examTime: document.getElementById("exam-time"),
    examStep: document.getElementById("exam-step"),
    examNumber: document.getElementById("exam-number"),
    examName: document.getElementById("exam-name"),
    examTag: document.getElementById("exam-tag"),
    examHint: document.getElementById("exam-hint"),
    toast: document.getElementById("toast"),
  };

  const errors = {
    active_exam: "Bạn đang có một bài thi chưa hoàn tất.",
    already_licensed: "Bằng lái ô tô của bạn vẫn còn hiệu lực.",
    database_error: "Không thể truy cập hồ sơ sát hạch lúc này.",
    exam_course_busy: "Sân sát hạch đang có người thi. Vui lòng chờ lượt.",
    exam_timeout: "Phiên sát hạch đã hết thời gian.",
    insufficient_funds: "Tài khoản ngân hàng không đủ tiền.",
    internal_error: "Hệ thống sát hạch đang gặp lỗi.",
    invalid_exam_session: "Phiên sát hạch không còn hợp lệ.",
    license_revoked: "Bằng lái đã bị thu hồi. Hãy liên hệ cơ quan chức năng.",
    payment_failed: "Không thể thu lệ phí từ tài khoản ngân hàng.",
    player_busy: "Yêu cầu trước đang được xử lý.",
    rate_limited: "Bạn thao tác quá nhanh, vui lòng thử lại.",
    renewal_available: "Bằng này đang thuộc diện gia hạn.",
    renewal_unavailable: "Chưa đến kỳ gia hạn hoặc đã quá thời gian gia hạn.",
    spawn_blocked: "Vị trí nhận xe thi đang bị cản trở.",
    spawn_failed: "Không thể tạo xe sát hạch; lệ phí thực hành đã được hoàn lại.",
    theory_already_passed: "Bạn đã đạt lý thuyết và không cần thi lại.",
    theory_required: "Bạn cần đạt lý thuyết trước khi đăng ký sát hạch thực hành.",
    theory_timeout: "Bài thi lý thuyết đã hết thời gian.",
    too_far: "Hãy đến gần quầy đăng ký sát hạch.",
  };

  function nuiPost(route, payload) {
    payload = payload || {};
    if (previewMode) return previewBridge(route, payload);
    return fetch("https://" + resourceName + "/" + route, {
      method: "POST",
      headers: { "Content-Type": "application/json; charset=UTF-8" },
      body: JSON.stringify(payload),
    }).then(function (response) {
      return response.json();
    }).catch(function () {
      return { ok: false, code: "internal_error" };
    });
  }

  function escapeHtml(value) {
    return String(value == null ? "" : value)
      .replaceAll("&", "&amp;")
      .replaceAll("<", "&lt;")
      .replaceAll(">", "&gt;")
      .replaceAll('"', "&quot;")
      .replaceAll("'", "&#039;");
  }

  function money(value) {
    return "$" + Math.max(0, Math.floor(Number(value) || 0)).toLocaleString("en-US");
  }

  function syncServerClock(serverNow) {
    const timestamp = Number(serverNow);
    if (Number.isFinite(timestamp) && timestamp > 0) {
      state.clockOffsetSeconds = timestamp - Date.now() / 1000;
    }
  }

  function setOpen(open, keepMounted) {
    state.open = open === true;
    document.documentElement.classList.toggle("open", state.open);
    document.documentElement.classList.toggle("closed", !state.open);
    el.app.setAttribute("aria-hidden", state.open ? "false" : "true");
    if (!state.open) {
      stopTimer();
      hideConfirm();
      if (!keepMounted && !previewMode) {
        requestAnimationFrame(function () {
          window.location.replace("./bootstrap.html?v=2.0.4");
        });
      }
    }
  }

  function showToast(message) {
    window.clearTimeout(state.toast);
    el.toast.textContent = message;
    el.toast.classList.add("show");
    state.toast = window.setTimeout(function () {
      el.toast.classList.remove("show");
    }, 4300);
  }

  function setPanelMode(mode) {
    el.panel.classList.toggle("is-quiz", mode === "quiz");
    el.panel.classList.toggle("is-result", mode === "result");
  }

  function serviceRow(row) {
    const classes = ["service-row"];
    if (row.disabled) classes.push("disabled");
    if (row.action) classes.push("actionable");
    const tagClass = row.tagClass ? " " + row.tagClass : "";
    const priceClass = row.priceClass ? " " + row.priceClass : "";
    const buttonClass = row.action === "renew" ? "button-renew" : "button-primary";
    const action = row.action
      ? '<button class="button ' + buttonClass + ' service-button" data-action="' + row.action + '" type="button">' + escapeHtml(row.button) + "</button>"
      : '<button class="button button-idle" type="button" disabled>' + escapeHtml(row.button) + "</button>";
    return '<article class="' + classes.join(" ") + '">' +
      '<img class="service-icon" src="' + row.icon + '" alt="">' +
      '<div class="service-copy"><div class="service-title"><strong>' + escapeHtml(row.name) + '</strong><span class="service-tag' + tagClass + '">' + escapeHtml(row.tag) + "</span></div>" +
      "<p>" + escapeHtml(row.description) + '</p><div class="chips">' +
      row.chips.map(function (chip) { return "<span>" + escapeHtml(chip) + "</span>"; }).join("") +
      '</div></div><div class="service-action"><div><div class="service-price' + priceClass + '">' + escapeHtml(row.price) + '</div><div class="service-time">' + escapeHtml(row.time) + "</div></div>" +
      action + "</div></article>";
  }

  function buildCarService(data) {
    const license = data.license || {};
    const qualified = data.theory && data.theory.qualified === true;
    const busy = data.availability && data.availability.carBusy === true;
    const eligibility = data.eligibility || {};
    const fees = data.fees || {};

    if (license.state === "revoked") {
      return {
        icon: "assets/icons/car-license.png", name: "Sát hạch ô tô", tag: "ĐÃ THU HỒI", tagClass: "busy",
        description: license.revokedReason || "Bằng lái đã bị cơ quan chức năng thu hồi.",
        chips: ["Không thể đăng ký", "Liên hệ LSPD"], price: "KHÓA", time: "không khả dụng", button: "Đã khóa", disabled: true,
      };
    }

    if (eligibility.action === "renew") {
      return {
        icon: "assets/icons/car-license.png", name: "Gia hạn bằng ô tô", tag: "B2", tagClass: "success",
        description: "Gia hạn thêm đúng 30 ngày. Bằng còn hạn được cộng từ ngày hết hạn cũ; bằng đã hết hạn được tính lại từ hôm nay.",
        chips: ["Thêm 30 ngày", "Không thi lại", "Giữ nguyên số bằng"], price: money(fees.renew), priceClass: "success",
        time: "xử lý ngay", button: "Gia hạn", action: "renew",
      };
    }

    if (license.state === "active") {
      const days = Math.max(0, Number(license.daysRemaining) || 0);
      return {
        icon: "assets/icons/car-license.png", name: "Bằng lái ô tô", tag: "ĐANG HIỆU LỰC", tagClass: "success",
        description: "Bằng B2 có hiệu lực đến " + (license.expiresDate || "—") + ". Có thể gia hạn trong 7 ngày cuối trước khi hết hạn.",
        chips: ["Còn " + days + " ngày", "Hạng B2", "Gia hạn 7 ngày cuối"], price: days + " NGÀY", priceClass: "success",
        time: "hết hạn " + (license.expiresDate || "—"), button: "Đang hiệu lực",
      };
    }

    const locked = !qualified;
    const unavailable = locked || busy;
    return {
      icon: "assets/icons/car-license.png", name: "Sát hạch ô tô", tag: busy ? "SÂN THI BẬN" : "B2", tagClass: busy ? "busy" : "",
      description: locked
        ? "Cần đạt phần thi lý thuyết ô tô B2 trước khi đăng ký sát hạch thực hành."
        : busy ? "Sân đang có thí sinh khác. Quyền thi lý thuyết của bạn vẫn được giữ nguyên."
          : "9 chặng: dây an toàn, dừng vạch, ghép dọc, đường tàu, tăng tốc và ghép ngang.",
      chips: ["Bắt đầu 100 điểm", "Đạt ≥ 80", "Tối đa 5 phút"], price: money(fees.practical),
      time: "tối đa 5 phút", button: locked ? "Cần lý thuyết" : busy ? "Sân bận" : "Đăng ký",
      action: unavailable ? null : "practical", disabled: unavailable,
    };
  }

  function buildMotorcycleService(data) {
    const license = data.motorcycleLicense || {};
    const qualified = data.motorcycleTheory && data.motorcycleTheory.qualified === true;
    const busy = data.availability && data.availability.motorcycleBusy === true;
    const fees = data.fees || {};
    const eligibility = data.motorcycleEligibility || {};

    if (license.state === "revoked") {
      return {
        icon: "assets/icons/moto-license.png", name: "Bằng lái xe máy", tag: "ĐÃ THU HỒI", tagClass: "busy",
        description: license.revokedReason || "Bằng A1 đã bị cơ quan chức năng thu hồi.",
        chips: ["Không thể đăng ký", "Liên hệ LSPD"], price: "KHÓA", time: "không khả dụng", button: "Đã khóa", disabled: true,
      };
    }

    if (eligibility.action === "renew") {
      return {
        icon: "assets/icons/moto-license.png", name: "Gia hạn bằng xe máy", tag: "A1", tagClass: "success",
        description: "Gia hạn thêm đúng 30 ngày. Bằng còn hạn được cộng từ ngày hết hạn cũ; bằng đã hết hạn được tính lại từ hôm nay.",
        chips: ["Thêm 30 ngày", "Không thi lại", "Giữ nguyên số bằng"], price: money(fees.motorcycleRenew), priceClass: "success",
        time: "xử lý ngay", button: "Gia hạn", action: "motorcycle_renew",
      };
    }

    if (license.state === "active") {
      const days = Math.max(0, Number(license.daysRemaining) || 0);
      return {
        icon: "assets/icons/moto-license.png", name: "Bằng lái xe máy", tag: "ĐANG HIỆU LỰC", tagClass: "success",
        description: "Bằng A1 có hiệu lực đến " + (license.expiresDate || "—") + ".",
        chips: ["Còn " + days + " ngày", "Hạng A1", "Đã hoàn thành"], price: "ĐÃ ĐẠT", priceClass: "success",
        time: "hết hạn " + (license.expiresDate || "—"), button: "Hoàn thành",
      };
    }

    const locked = !qualified;
    const unavailable = locked || busy;
    return {
      icon: "assets/icons/moto-license.png", name: "Sát hạch xe máy", tag: busy ? "SÂN THI BẬN" : "A1", tagClass: busy ? "busy" : "",
      description: locked
        ? "Cần đạt phần thi lý thuyết xe máy A1 trước khi đăng ký sát hạch xe máy."
        : busy ? "Sân đang có thí sinh khác. Hãy chờ đến khi cả làn A1/B2 trống."
          : "4 chặng: vòng số 8, tăng tốc 40 km/h, tránh cọc tiêu và đường gồ ghề.",
      chips: ["Bắt đầu 100 điểm", "Đạt ≥ 80", "Tối đa 5 phút"], price: money(fees.motorcyclePractical),
      time: "tối đa 5 phút", button: locked ? "Cần lý thuyết" : busy ? "Sân bận" : "Đăng ký",
      action: unavailable ? null : "motorcycle_practical", disabled: unavailable,
    };
  }

  function buildTheoryService(data, kind) {
    const isMotorcycle = kind === "motorcycle";
    const theory = (isMotorcycle ? data.motorcycleTheory : data.theory) || {};
    const fees = data.fees || {};
    const requirements = data.requirements || {};
    const total = Number(isMotorcycle ? requirements.motorcycleTheoryQuestions : requirements.theoryQuestions) || 10;
    const pass = Number(isMotorcycle ? requirements.motorcycleTheoryPass : requirements.theoryPass) || 8;
    const critical = Number(isMotorcycle ? requirements.motorcycleCriticalQuestions : requirements.criticalQuestions) || 0;
    const fee = isMotorcycle ? (fees.motorcycleTheory ?? fees.theory) : fees.theory;
    const label = isMotorcycle ? "Lý thuyết xe máy A1" : "Lý thuyết ô tô B2";
    const licenseClass = isMotorcycle ? "A1" : "B2";

    if (theory.qualified) {
      return {
        icon: "assets/icons/theory-test.png", name: label, tag: "ĐÃ ĐẠT", tagClass: "success",
        description: "Kết quả " + (theory.score || pass) + "/" + (theory.total || total) + " được lưu vĩnh viễn cho hạng " + licenseClass + ".",
        chips: ["Có hiệu lực vĩnh viễn", "Không cần thi lại", "Mở khóa sát hạch " + licenseClass], price: "ĐÃ ĐẠT", priceClass: "success",
        time: theory.passedDate ? "đạt ngày " + theory.passedDate : "hiệu lực vĩnh viễn", button: "Hoàn thành",
      };
    }

    const chips = [total + " câu"];
    if (critical > 0) chips.push(critical + " câu điểm liệt");
    chips.push("Khoảng 10 phút");
    return {
      icon: "assets/icons/theory-test.png", name: label, tag: licenseClass,
      description: total + " câu hỏi lý thuyết " + (isMotorcycle ? "xe máy A1" : "ô tô B2") + "; đúng ít nhất " + pass + "/" + total + (critical > 0 ? " và không được sai câu điểm liệt." : "."),
      chips: chips, price: money(fee),
      time: "tối đa 10 phút", button: "Đăng ký", action: isMotorcycle ? "motorcycle_theory" : "theory",
    };
  }

  function renderDashboard() {
    if (!state.data) return;
    state.view = "menu";
    setPanelMode("menu");
    const data = state.data;
    el.screen.innerHTML = '<div class="option-list">'
      + serviceRow(buildTheoryService(data, "motorcycle"))
      + serviceRow(buildMotorcycleService(data))
      + serviceRow(buildTheoryService(data, "car"))
      + serviceRow(buildCarService(data))
      + "</div>";
    el.footerNote.textContent = "Ngân hàng: " + money(data.balances && data.balances.bank) + " · phí chỉ thu khi xác nhận";
    const carBusy = data.availability && data.availability.carBusy === true;
    el.laneStatus.textContent = "A1 " + (carBusy ? "BẬN" : "TRỐNG") + " · B2 " + (carBusy ? "BẬN" : "TRỐNG");
    document.querySelectorAll(".service-button").forEach(function (button) {
      button.addEventListener("click", function () { showConfirm(button.dataset.action); });
    });

    const active = data.activeExam;
    if (active && active.phase === "theory" && active.theory) beginTheory(active.theory);
  }

  function confirmCopy(action) {
    const fees = state.data && state.data.fees || {};
    const requirements = state.data && state.data.requirements || {};
    if (action === "theory") {
      const total = Number(requirements.theoryQuestions) || 10;
      const pass = Number(requirements.theoryPass) || 8;
      const critical = Number(requirements.criticalQuestions) || 0;
      return {
        kicker: "XÁC NHẬN ĐĂNG KÝ", title: "Đăng ký thi lý thuyết ô tô B2?",
        subtitle: total + " câu · đúng ≥ " + pass + "/" + total + (critical > 0 ? " · sai một câu điểm liệt là trượt." : "."),
        label: "Phí thi lý thuyết B2", price: money(fees.theory),
      };
    }
    if (action === "motorcycle_theory") {
      const total = Number(requirements.motorcycleTheoryQuestions) || 10;
      const pass = Number(requirements.motorcycleTheoryPass) || 8;
      const critical = Number(requirements.motorcycleCriticalQuestions) || 0;
      return {
        kicker: "XÁC NHẬN ĐĂNG KÝ", title: "Đăng ký thi lý thuyết xe máy A1?",
        subtitle: total + " câu · đúng ≥ " + pass + "/" + total + (critical > 0 ? " · sai một câu điểm liệt là trượt." : "."),
        label: "Phí thi lý thuyết A1", price: money(fees.motorcycleTheory ?? fees.theory),
      };
    }
    if (action === "practical") return {
      kicker: "XÁC NHẬN ĐĂNG KÝ", title: "Đăng ký sát hạch ô tô B2?",
      subtitle: "Bắt đầu 100 điểm · đạt từ 80 điểm · tối đa 5 phút · một số lỗi sẽ bị loại ngay.",
      label: "Phí thi sát hạch", price: money(fees.practical),
    };
    if (action === "motorcycle_practical") return {
      kicker: "XÁC NHẬN ĐĂNG KÝ", title: "Đăng ký sát hạch xe máy A1?",
      subtitle: "4 chặng · bắt đầu 100 điểm · đạt từ 80 điểm · tối đa 5 phút · chạm vạch hoặc cọc bị trừ 5 điểm.",
      label: "Phí thi sát hạch A1", price: money(fees.motorcyclePractical),
    };
    if (action === "motorcycle_renew") return {
      kicker: "XÁC NHẬN GIA HẠN", title: "Gia hạn bằng xe máy A1 thêm 30 ngày?",
      subtitle: "Bằng còn hiệu lực được cộng tiếp từ ngày hết hạn cũ; bằng đã hết hạn trong kỳ gia hạn được tính lại từ hôm nay.",
      label: "Phí gia hạn A1", price: money(fees.motorcycleRenew),
    };
    if (action === "renew") return {
      kicker: "XÁC NHẬN GIA HẠN", title: "Gia hạn bằng lái thêm 30 ngày?",
      subtitle: "Bằng còn hiệu lực được cộng tiếp từ ngày hết hạn cũ; bằng đã hết hạn trong kỳ gia hạn được tính 30 ngày từ hôm nay.",
      label: "Phí gia hạn 30 ngày", price: money(fees.renew),
    };
    const isMotorcycleQuit = state.theory && state.theory.theoryType === "motorcycle";
    const quitFee = isMotorcycleQuit ? (fees.motorcycleTheory ?? fees.theory) : fees.theory;
    return {
      kicker: "BỎ BÀI THI", title: "Bỏ phần thi lý thuyết?",
      subtitle: "Kết quả hiện tại bị huỷ và lệ phí " + money(quitFee) + " không được hoàn lại.",
      label: "Phí mất trắng", price: money(quitFee),
    };
  }

  function showConfirm(action) {
    if (!action || state.busy) return;
    state.confirmAction = action;
    const copy = confirmCopy(action);
    el.confirmKicker.textContent = copy.kicker;
    el.confirmTitle.textContent = copy.title;
    el.confirmSubtitle.textContent = copy.subtitle;
    el.confirmFeeLabel.textContent = copy.label;
    el.confirmPrice.textContent = copy.price;
    el.confirm.classList.add("visible");
    el.confirm.setAttribute("aria-hidden", "false");
  }

  function hideConfirm() {
    state.confirmAction = null;
    el.confirm.classList.remove("visible");
    el.confirm.setAttribute("aria-hidden", "true");
  }

  async function refreshData() {
    const response = await nuiPost("refresh");
    if (response && response.ok && response.data) {
      state.data = response.data;
      syncServerClock(response.data.serverNow);
      return true;
    }
    showToast(errors[response && response.code] || "Không thể làm mới hồ sơ.");
    return false;
  }

  async function performAction(action) {
    if (state.busy) return;
    state.busy = true;
    let response;
    if (action === "theory") response = await nuiPost("startTheory");
    else if (action === "motorcycle_theory") response = await nuiPost("startMotorcycleTheory");
    else if (action === "practical") response = await nuiPost("beginPractical");
    else if (action === "motorcycle_practical") response = await nuiPost("beginMotorcyclePractical");
    else if (action === "motorcycle_renew") response = await nuiPost("renewMotorcycleLicense");
    else if (action === "renew") response = await nuiPost("renewLicense");
    else if (action === "quit") response = await nuiPost("cancelTheory", { token: state.theory && state.theory.token });
    state.busy = false;

    if (!response || response.ok !== true) {
      showToast(errors[response && response.code] || "Không thể xử lý yêu cầu lúc này.");
      if (state.view === "menu") renderDashboard();
      return;
    }

    if (action === "theory" || action === "motorcycle_theory") {
      if (state.data && state.data.balances) state.data.balances.bank = response.balance;
      beginTheory(response.theory);
      return;
    }
    if (action === "practical" || action === "motorcycle_practical") {
      if (previewMode) {
        showPracticalHud({
          score: 100, timeText: "05:00", licenseClass: action === "motorcycle_practical" ? "A1" : "B2",
          section: 1, totalSections: action === "motorcycle_practical" ? 4 : 9,
          name: action === "motorcycle_practical" ? "Vòng số 8" : "Thắt dây an toàn",
          tag: action === "motorcycle_practical" ? "KHÔNG CHẠM VẠCH" : "LOẠI",
          hint: action === "motorcycle_practical"
            ? "Đi theo đường tím qua trọn hình số 8. Chạm vạch giới hạn sẽ bị trừ 5 điểm."
            : "Bấm B để thắt dây. Rời khu xuất phát khi chưa thắt sẽ bị loại ngay.",
        });
      }
      return;
    }
    if (action === "renew" || action === "motorcycle_renew") {
      if (state.data && state.data.balances) state.data.balances.bank = response.balance;
      renderRenewalResult(response);
      return;
    }
    if (action === "quit") {
      state.theory = null;
      state.answers = {};
      stopTimer();
      if (await refreshData()) renderDashboard();
    }
  }

  function beginTheory(theory) {
    if (!theory || !Array.isArray(theory.questions) || theory.questions.length === 0) {
      showToast("Dữ liệu câu hỏi không hợp lệ.");
      return;
    }
    state.theory = theory;
    state.question = 0;
    state.answers = {};
    state.view = "theory";
    renderTheory();
    startTimer();
  }

  function renderTheory() {
    const theory = state.theory;
    if (!theory || !theory.questions || !theory.questions.length) return renderDashboard();
    state.view = "theory";
    setPanelMode("quiz");
    const question = theory.questions[state.question];
    const labels = ["A", "B", "C", "D", "E", "F"];
    const progress = Math.round((state.question / theory.questions.length) * 100);
    const hasCritical = theory.questions.some(function (q) { return q && q.critical === true; });
    const licenseClass = theory.licenseClass || (theory.theoryType === "motorcycle" ? "A1" : "B2");
    el.screen.innerHTML =
      '<div class="quiz-escape"><button id="quit-theory" class="escape-button" type="button"><kbd>ESC</kbd><span>Bỏ thi</span></button></div>' +
      '<section class="quiz-card"><header class="quiz-header"><div><h2>THI LÝ THUYẾT ' + escapeHtml(licenseClass) + '</h2><p>Đúng ≥ ' +
      theory.passCount + "/" + theory.questions.length + (hasCritical ? " · sai 1 câu điểm liệt là trượt" : "") + "</p></div>" +
      '<div class="quiz-meta">' + (question.critical ? '<span class="critical-badge">CÂU ĐIỂM LIỆT</span>' : "") +
      '<span id="quiz-timer" class="counter">--:--</span><span class="counter">' + (state.question + 1) + "/" + theory.questions.length +
      '</span></div></header><div class="quiz-progress"><span style="width:' + progress + '%"></span></div>' +
      '<div class="question-body"><h3>' + escapeHtml(question.prompt) + '</h3><div class="answers">' +
      question.options.map(function (option, index) {
        return '<button class="answer" data-answer="' + (index + 1) + '" type="button"><b>' + labels[index] +
          "</b><span>" + escapeHtml(option) + "</span></button>";
      }).join("") + "</div></div></section>";

    document.getElementById("quit-theory").addEventListener("click", function () { showConfirm("quit"); });
    document.querySelectorAll(".answer").forEach(function (button) {
      button.addEventListener("click", function () {
        if (state.busy) return;
        state.answers[question.id] = Number(button.dataset.answer);
        if (state.question >= theory.questions.length - 1) submitTheory();
        else {
          state.question += 1;
          renderTheory();
          updateTimer();
        }
      });
    });
    updateTimer();
  }

  async function submitTheory() {
    if (state.busy || !state.theory) return;
    state.busy = true;
    const questions = state.theory.questions;
    const response = await nuiPost("submitTheory", {
      token: state.theory.token,
      answers: questions.map(function (question) {
        return { questionId: question.id, answer: state.answers[question.id] };
      }),
    });
    state.busy = false;
    stopTimer();
    if (!response || response.ok !== true) {
      showToast(errors[response && response.code] || "Không thể chấm bài lúc này.");
      renderTheory();
      startTimer();
      return;
    }
    if (response.code === "theory_passed") renderTheoryResult(response, true);
    else renderTheoryResult(response, false);
  }

  function renderTheoryResult(response, passed) {
    state.view = "result";
    setPanelMode("result");
    const criticalText = response.criticalFailed ? "Bạn đã trả lời sai ít nhất một câu điểm liệt." : "";
    const licenseClass = response.licenseClass || (response.theoryType === "motorcycle" ? "A1" : "B2");
    el.screen.innerHTML =
      '<section class="result-card' + (passed ? "" : " failed") + '"><div class="result-glyph">' + (passed ? "✓" : "×") +
      "</div><h2>" + (passed ? "ĐẠT LÝ THUYẾT " + escapeHtml(licenseClass) : "CHƯA ĐẠT LÝ THUYẾT " + escapeHtml(licenseClass)) + "</h2><p>" +
      (passed
        ? "Kết quả được lưu vĩnh viễn cho nhân vật. Từ bây giờ bạn có thể đăng ký sát hạch thực hành hạng " + escapeHtml(licenseClass) + "."
        : (criticalText || "Chưa đạt số câu đúng tối thiểu. Lệ phí lý thuyết không được hoàn lại.")) +
      '</p><div class="result-score">' + escapeHtml(response.score) + "/" + escapeHtml(response.total) +
      '</div><div class="result-actions"><button id="result-menu" class="button button-primary" type="button">VỀ DANH SÁCH</button></div></section>';
    document.getElementById("result-menu").addEventListener("click", async function () {
      state.theory = null;
      state.answers = {};
      if (await refreshData()) renderDashboard();
    });
  }

  function renderRenewalResult(response) {
    const license = response.license || {};
    state.view = "result";
    setPanelMode("result");
    el.screen.innerHTML =
      '<section class="result-card"><div class="result-glyph">✓</div><h2>GIA HẠN THÀNH CÔNG</h2>' +
      "<p>Đã cộng đúng " + escapeHtml(response.addedDays || 30) + " ngày vào thời hạn hợp lệ của bằng. Số bằng được giữ nguyên.</p>" +
      '<div class="result-score">' + escapeHtml(response.previousExpiresDate || "—") + " → " + escapeHtml(license.expiresDate || "—") +
      '</div><div class="result-actions"><button id="result-menu" class="button button-primary" type="button">VỀ DANH SÁCH</button></div></section>';
    document.getElementById("result-menu").addEventListener("click", async function () {
      if (await refreshData()) renderDashboard();
    });
  }

  function startTimer() {
    stopTimer();
    updateTimer();
    state.timer = window.setInterval(updateTimer, 1000);
  }

  function stopTimer() {
    if (state.timer) window.clearInterval(state.timer);
    state.timer = null;
  }

  let practicalHudLayoutFrame = 0;
  let practicalHudBottom = 0;

  function reportPracticalHudLayout(visible) {
    window.cancelAnimationFrame(practicalHudLayoutFrame);
    if (!visible) {
      practicalHudBottom = 0;
      void nuiPost("practicalHudLayout", { visible: false, bottom: 0 });
      return;
    }

    practicalHudLayoutFrame = window.requestAnimationFrame(function () {
      if (!state.practicalHudVisible) return;
      const computed = window.getComputedStyle(el.hud);
      const top = Number.parseFloat(computed.top);
      const bottom = Math.ceil((Number.isFinite(top) ? top : el.hud.getBoundingClientRect().top) + el.hud.offsetHeight);
      if (Math.abs(bottom - practicalHudBottom) < 1) return;
      practicalHudBottom = bottom;
      void nuiPost("practicalHudLayout", { visible: true, bottom: bottom });
    });
  }

  function updateTimer() {
    const target = document.getElementById("quiz-timer");
    if (!target || !state.theory) return;
    const serverNow = Math.floor(Date.now() / 1000 + state.clockOffsetSeconds);
    const remaining = Math.max(0, Number(state.theory.expiresAt || 0) - serverNow);
    target.textContent = String(Math.floor(remaining / 60)).padStart(2, "0") + ":" + String(remaining % 60).padStart(2, "0");
    if (remaining <= 0) {
      stopTimer();
      showToast("Bài thi đã hết 10 phút. Server sẽ từ chối kết quả nộp muộn.");
    }
  }

  function updatePracticalHud(data) {
    data = data || {};
    const score = Math.max(0, Number(data.score) || 0);
    if (data.licenseClass) el.examClass.textContent = data.licenseClass;
    el.examScore.textContent = String(score);
    el.examScore.style.color = score < 80 ? "var(--red)" : "var(--green)";
    el.examTime.textContent = data.timeText || "05:00";
    el.examTime.style.color = data.urgent ? "var(--red)" : "var(--text)";
    const section = Math.max(1, Number(data.section) || 1);
    const total = Math.max(section, Number(data.totalSections) || 9);
    el.examStep.textContent = section + " / " + total;
    el.examNumber.textContent = String(section).padStart(2, "0");
    el.examName.textContent = data.name || "Đi theo đường sát hạch";
    el.examTag.textContent = data.tag || "";
    el.examHint.textContent = data.hint || "Đi theo đường dẫn đang hiển thị trên sân thi.";
    if (state.practicalHudVisible) reportPracticalHudLayout(true);
  }

  function showPracticalHud(data) {
    setOpen(false, true);
    updatePracticalHud(data);
    state.practicalHudVisible = true;
    el.hud.classList.add("visible");
    el.hud.setAttribute("aria-hidden", "false");
    reportPracticalHudLayout(true);
  }

  function hidePracticalHud() {
    state.practicalHudVisible = false;
    el.hud.classList.remove("visible");
    el.hud.setAttribute("aria-hidden", "true");
    reportPracticalHudLayout(false);
  }

  window.addEventListener("resize", function () {
    if (state.practicalHudVisible) reportPracticalHudLayout(true);
  });

  if (typeof window.ResizeObserver === "function") {
    new window.ResizeObserver(function () {
      if (state.practicalHudVisible) reportPracticalHudLayout(true);
    }).observe(el.hud);
  }

  async function closeUi() {
    await nuiPost("close");
    setOpen(false, false);
  }

  function handleEscape() {
    if (el.confirm.classList.contains("visible")) return hideConfirm();
    if (state.view === "theory") return showConfirm("quit");
    if (state.open) closeUi();
  }

  el.close.addEventListener("click", handleEscape);
  el.confirmCancel.addEventListener("click", hideConfirm);
  el.confirmAccept.addEventListener("click", function () {
    const action = state.confirmAction;
    hideConfirm();
    performAction(action);
  });
  window.addEventListener("keydown", function (event) {
    if (event.key === "Escape") handleEscape();
  });

  window.addEventListener("message", function (event) {
    const message = event.data || {};
    if (message.action === "open" && message.data) {
      hidePracticalHud();
      state.data = message.data;
      syncServerClock(message.data.serverNow);
      setOpen(true, true);
      renderDashboard();
    } else if (message.action === "close") {
      setOpen(false, message.keepMounted === true);
    } else if (message.action === "practicalHud:show") {
      showPracticalHud(message.data);
    } else if (message.action === "practicalHud:update") {
      updatePracticalHud(message.data);
    } else if (message.action === "practicalHud:hide") {
      hidePracticalHud();
    } else if (message.action === "unmount") {
      hidePracticalHud();
      setOpen(false, false);
    }
  });

  function previewTheory() {
    const prompts = [
      "Khi đèn tín hiệu giao thông chuyển sang màu đỏ, người điều khiển phương tiện phải làm gì?",
      "Khi gặp đèn tín hiệu màu vàng, người lái xe nên làm gì?",
      "Khi gặp biển STOP, người điều khiển phương tiện phải làm gì?",
      "Người đã sử dụng rượu bia có được phép điều khiển phương tiện không?",
      "Trước khi chuyển làn, người lái xe cần làm gì?",
      "Khi có xe ưu tiên phát tín hiệu phía sau, bạn phải làm gì?",
      "Khi đến giao lộ không có đèn tín hiệu, người lái xe nên làm gì?",
      "Khoảng cách với phương tiện phía trước nên như thế nào?",
      "Khi trời mưa hoặc mặt đường trơn, người lái xe nên làm gì?",
      "Khi người đi bộ đang qua đường đúng phần đường, bạn phải làm gì?",
      "Trước khi rẽ trái hoặc rẽ phải, người lái xe cần làm gì?",
      "Điều kiện quan trọng nhất khi muốn vượt phương tiện khác là gì?",
      "Có được vượt xe tại đoạn đường bị che khuất tầm nhìn không?",
      "Khi phát hiện tai nạn giao thông phía trước, người lái xe nên làm gì?",
      "Vạch kẻ đường liền có ý nghĩa gì?",
      "Khi xảy ra va chạm nghiêm trọng, người điều khiển nên làm gì?",
      "Khi nào nên sử dụng còi xe?",
      "Khi xe phía trước bật tín hiệu chuẩn bị rẽ, bạn nên làm gì?",
      "Khi đi qua khu vực đông người, người lái xe nên làm gì?",
      "Trước khi bắt đầu điều khiển phương tiện, người lái nên làm gì?",
    ];
    const critical = new Set([0, 3, 9, 15]);
    return {
      token: "preview-theory-token",
      mode: "theory",
      expiresAt: Math.floor(Date.now() / 1000) + 600,
      passCount: 16,
      questions: prompts.map(function (prompt, index) {
        return {
          id: "preview_" + index,
          prompt: prompt,
          critical: critical.has(index),
          options: ["Phương án A", "Phương án B", "Phương án C", "Phương án D"],
        };
      }),
    };
  }

  function previewData() {
    const variant = params.get("preview") || "none";
    const now = Math.floor(Date.now() / 1000);
    const data = {
      serverNow: now,
      citizenId: "PRP00142",
      name: "Nguyễn Minh Khang",
      balances: { bank: 18450, cash: 2450 },
      paymentAccount: "bank",
      theory: { qualified: false },
      availability: { motorcycleBusy: variant === "busy", carBusy: variant === "busy" },
      fees: { theory: 2000, practical: 5000, motorcyclePractical: 5000, motorcycleRenew: 3000, renew: 3000 },
      requirements: { theoryQuestions: 20, theoryPass: 16, criticalQuestions: 4, practicalPass: 80, practicalSeconds: 300, motorcyclePracticalPass: 80, motorcyclePracticalSeconds: 300, standardPenalty: 5, licenseDays: 30 },
      eligibility: { action: "theory", renewalWindowDays: 7, renewalGraceDays: 30 },
      motorcycleEligibility: { action: "theory", renewalWindowDays: 7, renewalGraceDays: 30 },
      license: { state: "none", class: "B2", issuedDate: "—", expiresDate: "—" },
      motorcycleLicense: { state: "none", class: "A1", issuedDate: "—", expiresDate: "—" },
      activeExam: null,
    };
    if (["qualified", "busy", "active", "renew", "expired"].includes(variant)) {
      data.theory = { qualified: true, passedDate: "25/08/2026", score: 18, total: 20 };
      data.eligibility.action = "practical";
      data.motorcycleEligibility.action = "practical";
    }
    if (variant === "active") {
      data.license = { state: "active", class: "B2", serial: "PRP-B-2608-P00142-0831", issuedDate: "25/08/2026", expiresDate: "24/09/2026", daysRemaining: 30 };
      data.eligibility.action = "none";
    } else if (variant === "renew") {
      data.license = { state: "active", class: "B2", serial: "PRP-B-2608-P00142-0831", issuedDate: "25/08/2026", expiresDate: "29/08/2026", daysRemaining: 4 };
      data.eligibility.action = "renew";
    } else if (variant === "expired") {
      data.license = { state: "expired", class: "B2", serial: "PRP-B-2608-P00142-0831", issuedDate: "20/07/2026", expiresDate: "20/08/2026", daysRemaining: -5 };
      data.eligibility.action = "renew";
    } else if (variant === "revoked") {
      data.license = { state: "revoked", class: "B2", revokedReason: "Thu hồi theo quyết định của LSPD" };
      data.eligibility.action = "none";
    } else if (variant === "theory") {
      data.activeExam = { phase: "theory", theory: previewTheory() };
    }
    return data;
  }

  async function previewBridge(route) {
    await new Promise(function (resolve) { window.setTimeout(resolve, 90); });
    if (route === "close" || route === "cancelTheory") return { ok: true };
    if (route === "startTheory") {
      state.data.balances.bank -= state.data.fees.theory;
      return { ok: true, code: "theory_started", balance: state.data.balances.bank, theory: previewTheory() };
    }
    if (route === "submitTheory") {
      state.data.theory = { qualified: true, passedDate: "25/08/2026", score: 18, total: 20 };
      state.data.eligibility.action = "practical";
      return { ok: true, code: "theory_passed", score: 18, total: 20 };
    }
    if (route === "beginPractical" || route === "beginMotorcyclePractical") return { ok: true, code: "practical_started" };
    if (route === "renewLicense" || route === "renewMotorcycleLicense") {
      state.data.balances.bank -= state.data.fees.renew;
      return {
        ok: true, code: "license_renewed", balance: state.data.balances.bank, addedDays: 30,
        previousExpiresDate: state.data.license.expiresDate || "29/08/2026",
        license: { serial: "PRP-B-2608-P00142-0831", expiresDate: "29/09/2026" },
      };
    }
    if (route === "refresh") return { ok: true, data: state.data };
    return { ok: true };
  }

  if (previewMode) {
    if (params.get("preview") === "practical") {
      showPracticalHud({
        score: 95,
        timeText: "03:21",
        section: 3,
        totalSections: 9,
        name: "Nhường người đi bộ",
        tag: "4 / 10 GIÂY",
        hint: "Tiến tới điểm nhường đường, dừng trước vạch đỏ và giữ xe đứng yên đủ 10 giây. Vượt qua vạch trước khi hoàn tất sẽ bị loại.",
      });
    } else {
      state.data = previewData();
      syncServerClock(state.data.serverNow);
      setOpen(true, true);
      renderDashboard();
    }
  } else {
    nuiPost("ready", { page: "dmv" });
  }
})();
