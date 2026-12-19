/* =========================================================
   ABFverify — Dashboard Base JS  (Redesigned)
   Sidebar / theme / logout modal / notice modal / FAB helpers
========================================================= */

(function () {
    "use strict";

    /* =============================
       SIDEBAR
    ============================= */

    const sidebar = document.getElementById("sidebar");
    const overlay = document.getElementById("overlay");
    const hamburger = document.getElementById("hamburger");

    function openSidebar() {
        if (!sidebar || !overlay) return;
        sidebar.classList.add("active");
        overlay.classList.add("active");
    }

    function closeSidebar() {
        if (!sidebar || !overlay) return;
        sidebar.classList.remove("active");
        overlay.classList.remove("active");
    }

    if (hamburger) {
        hamburger.addEventListener("click", openSidebar);
    }

    if (overlay) {
        overlay.addEventListener("click", closeSidebar);
    }


    /* =============================
       THEME TOGGLE  (dark / light)
    ============================= */

    const themeToggle = document.getElementById("themeToggle");

    function setTheme(isLight) {

        document.body.classList.remove("light", "dark");
        document.body.classList.add(isLight ? "light" : "dark");

        if (themeToggle) {
            themeToggle.innerHTML = isLight
                ? '<i class="fa-solid fa-moon"></i><span>Dark Mode</span>'
                : '<i class="fa-solid fa-sun"></i><span>Light Mode</span>';
        }

        localStorage.setItem("theme", isLight ? "light" : "dark");
    }

    const savedTheme = localStorage.getItem("theme");

    if (savedTheme === "light" || savedTheme === "dark") {
        setTheme(savedTheme === "light");
    } else {
        setTheme(true);
    }

    if (themeToggle) {
        themeToggle.addEventListener("click", function () {
            const isCurrentlyLight = document.body.classList.contains("light");
            setTheme(!isCurrentlyLight);
        });
    }


    /* =============================
       LOGOUT MODAL
    ============================= */

    document.addEventListener("DOMContentLoaded", function () {

        const logoutButtons = document.querySelectorAll(".logout-trigger");
        const logoutModal = document.getElementById("logoutModal");
        const cancelLogout = document.getElementById("cancelLogout");

        if (!logoutModal || !cancelLogout) return;

        function openLogoutModal() {
            logoutModal.classList.add("show");
            document.body.style.overflow = "hidden";
        }

        function closeLogoutModal() {
            logoutModal.classList.remove("show");
            document.body.style.overflow = "";
        }

        logoutButtons.forEach(function (button) {
            button.addEventListener("click", function (e) {
                e.preventDefault();
                openLogoutModal();
            });
        });

        cancelLogout.addEventListener("click", closeLogoutModal);

        logoutModal.addEventListener("click", function (e) {
            if (e.target === logoutModal) closeLogoutModal();
        });

        document.addEventListener("keydown", function (e) {
            if (e.key === "Escape" && logoutModal.classList.contains("show")) {
                closeLogoutModal();
            }
        });
    });


    /* =============================
       NOTICE MODAL (session dismiss)
    ============================= */

    document.addEventListener("DOMContentLoaded", function () {
        const modal = document.getElementById("noticeModal");
        const btnGotIt = document.getElementById("btnGotIt");

        if (!modal) return;

        if (!sessionStorage.getItem("noticeDismissed")) {
            modal.style.display = "flex";
        } else {
            modal.style.display = "none";
        }

        if (btnGotIt) {
            btnGotIt.addEventListener("click", function () {
                modal.style.display = "none";
                sessionStorage.setItem("noticeDismissed", "true");
            });
        }
    });


    /* =============================
       FAB helpers:
       - badge placement (called by the inline onclick too)
       - collapse on ANY tap/click outside the FAB
    ============================= */

    const fabGroup = document.getElementById("fabGroup");
    const fabMainBadge = document.getElementById("fabMainBadge");
    const fabChatBadge = document.getElementById("fabChatBadge");
    let unreadReplies = 0;

    function placeFabBadge() {
        if (!fabMainBadge || !fabChatBadge || !fabGroup) return;
        const isOpen = fabGroup.classList.contains("open");
        if (unreadReplies > 0) {
            if (isOpen) {
                fabChatBadge.textContent = unreadReplies;
                fabChatBadge.style.display = "flex";
                fabMainBadge.style.display = "none";
            } else {
                fabMainBadge.textContent = unreadReplies;
                fabMainBadge.style.display = "flex";
                fabChatBadge.style.display = "none";
            }
        } else {
            fabMainBadge.style.display = "none";
            fabChatBadge.style.display = "none";
        }
    }
    window.placeFabBadge = placeFabBadge;

    function closeFab() {
        if (!fabGroup) return;
        if (fabGroup.classList.contains("open")) {
            fabGroup.classList.remove("open");
            placeFabBadge();
        }
    }

    if (fabGroup) {
        // press ANYTHING else on the screen -> collapse
        document.addEventListener("click", function (e) {
            if (!fabGroup.contains(e.target)) closeFab();
        });
        document.addEventListener("touchstart", function (e) {
            if (!fabGroup.contains(e.target)) closeFab();
        }, { passive: true });

        document.addEventListener("keydown", function (e) {
            if (e.key === "Escape") closeFab();
        });
    }

    function pollUserBadge() {
        fetch("/support-chat/badge/")
            .then(function (r) { return r.json(); })
            .then(function (d) {
                unreadReplies = d.count || 0;
                placeFabBadge();
            })
            .catch(function () {});
    }

    pollUserBadge();
    setInterval(pollUserBadge, 15000);


    /* =============================
       REDEEM MODAL OPEN (gift FAB sub-button)
    ============================= */

    const redeemBtn = document.getElementById("redeemFloatBtn");
    const redeemModal = document.getElementById("redeemModal");
    const redeemClose = document.querySelector("[data-redeem-close]");

    if (redeemBtn && redeemModal) {
        redeemBtn.addEventListener("click", function (e) {
            e.preventDefault();
            e.stopPropagation();
            if (fabGroup) fabGroup.classList.remove("open");
            redeemModal.classList.add("show");
            redeemModal.style.display = "flex";
            document.body.style.overflow = "hidden";
        });
    }

    if (redeemClose && redeemModal) {
        redeemClose.addEventListener("click", function () {
            redeemModal.classList.remove("show");
            redeemModal.style.display = "none";
            document.body.style.overflow = "";
        });
    }




/* =============================
   REDEEM CODE AJAX SUBMISSION
============================= */

document.addEventListener("submit", async function (e) {
    const form = e.target;

    if (!form || form.id !== "redeemForm") {
        return;
    }

    // Stop normal browser form submission.
    e.preventDefault();
    e.stopPropagation();

    const input = document.getElementById("redeemCodeInput");
    const message = document.getElementById("redeemMessage");
    const submitBtn = document.getElementById("redeemSubmitBtn");

    if (!input || !message || !submitBtn) {
        console.error("Redeem form elements are missing.");
        return;
    }

    const code = input.value.trim();

    message.style.display = "none";
    message.textContent = "";
    message.className = "";

    if (!code) {
        message.textContent = "Please enter a code.";
        message.className = "error";
        message.style.display = "block";
        return;
    }

    submitBtn.disabled = true;
    submitBtn.innerHTML =
        '<i class="fa-solid fa-spinner fa-spin"></i> Redeeming...';

    try {
        const response = await fetch(form.action, {
            method: "POST",
            body: new FormData(form),
            credentials: "same-origin",
            headers: {
                "X-Requested-With": "XMLHttpRequest",
                "Accept": "application/json"
            }
        });

        const data = await response.json();

        if (!response.ok || !data.success) {
            message.textContent =
                data.error || "Unable to redeem this code.";

            message.className = "error";
            message.style.display = "block";
            return;
        }

        message.textContent =
            "Success! ₦" + Number(data.amount).toLocaleString(
                "en-NG",
                {
                    minimumFractionDigits: 2,
                    maximumFractionDigits: 2
                }
            ) + " has been credited to your wallet.";

        message.className = "success";
        message.style.display = "block";

        input.value = "";

        if (data.new_balance !== null) {
            const wallet = document.querySelector(".topbar-user .wallet");

            if (wallet) {
                wallet.textContent =
                    "₦" + Number(data.new_balance).toLocaleString(
                        "en-NG",
                        {
                            minimumFractionDigits: 2,
                            maximumFractionDigits: 2
                        }
                    );
            }
        }

    } catch (error) {
        console.error("Redeem request failed:", error);

        message.textContent =
            "Unable to process your request. Please try again.";

        message.className = "error";
        message.style.display = "block";

    } finally {
        submitBtn.disabled = false;
        submitBtn.innerHTML =
            '<i class="fa-solid fa-gift"></i> Redeem Code';
    }

}, true);



function pollUserBadge() {
    fetch("/support-chat/badge/")
        .then(function (r) { return r.json(); })
        .then(function (d) {
            unreadReplies = d.count || 0;
            placeFabBadge();          // shows/moves/hides the badge live
        })
        .catch(function () {});
}

pollUserBadge();
setInterval(pollUserBadge, 15000);   // <- checks every 15 seconds

})();