"use strict";

const $ = id => document.getElementById(id);

let auth;
let config;
let account;
let polling;
let loading = false;

function message(text) {
    $("message").textContent = text;
}

function initAnalytics(id) {
    if (!id || !/^G-[A-Z0-9]+$/.test(id)) return;

    window.dataLayer = window.dataLayer || [];

    window.gtag = function () {
        window.dataLayer.push(arguments);
    };

    const script = document.createElement("script");
    script.async = true;
    script.src =
        "https://www.googletagmanager.com/gtag/js?id=" + id;

    document.head.appendChild(script);

    gtag("js", new Date());
    gtag("config", id, {
        page_location: location.origin + "/"
    });
}

async function api(path, options = {}, asBlob = false) {
    const result = await auth.acquireTokenSilent({
        account: account,
        scopes: [config.scope]
    });

    const headers = new Headers(options.headers || {});
    headers.set("Authorization", "Bearer " + result.accessToken);

    const response = await fetch(path, {
        ...options,
        headers: headers
    });

    if (asBlob && response.ok) return response.blob();

    const data = await response.json();

    if (!response.ok) {
        throw new Error(data.error || "Request failed");
    }

    return data;
}

async function loadPhotos() {
    if (loading || !account) return;
    loading = true;

    try {
        const photos = await api("/api/photos");
        const gallery = $("gallery");

        gallery.replaceChildren();

        if (!photos.length) {
            gallery.textContent = "No photos yet. Upload your first photo.";
        }

        for (const photo of photos) {
            const card = document.createElement("article");
            card.className = "photo-card";

            if (photo.url) {
                const image = document.createElement("img");
                const blob = await api(photo.url, {}, true);
                const imageUrl = URL.createObjectURL(blob);
                image.onload = image.onerror = () =>
                    URL.revokeObjectURL(imageUrl);
                image.src = imageUrl;
                image.alt = photo.title;
                card.appendChild(image);
            }

            const title = document.createElement("h3");
            title.textContent = photo.title;
            card.appendChild(title);

            const status = document.createElement("span");
            status.className = "status";

            if (photo.status === "READY") {
                status.classList.add("ready");
            }

            status.textContent = photo.status;
            card.appendChild(status);

            gallery.appendChild(card);
        }

        clearTimeout(polling);

        if (photos.some(p => p.status === "PENDING")) {
            polling = setTimeout(loadPhotos, 2000);
        }

    } catch (error) {
        message(error.message);
    } finally {
        loading = false;
    }
}

async function initialize() {
    try {
        config = await fetch("/api/config").then(r => r.json());

        auth = new msal.PublicClientApplication({
            auth: {
                clientId: config.clientId,
                authority:
                    "https://login.microsoftonline.com/" + config.tenantId,
                redirectUri: location.origin + "/",
                postLogoutRedirectUri: location.origin + "/"
            },
            cache: {
                cacheLocation: "sessionStorage"
            }
        });

        await auth.initialize();

        const result = await auth.handleRedirectPromise();

        account = result?.account ||
                  auth.getActiveAccount() ||
                  auth.getAllAccounts()[0];

        initAnalytics(config.measurementId);

        $("login").disabled = false;

        if (account) {
            auth.setActiveAccount(account);
            $("username").textContent = account.name || "Signed in";
            $("login").hidden = true;
            $("logout").hidden = false;
            $("workspace").hidden = false;

            await loadPhotos();
        } else {
            message("Sign in to access your private photo gallery.");
        }

    } catch (error) {
        message("Initialization failed: " + error.message);
    }
}

$("login").addEventListener("click", async () => {
    try {
        await auth.loginRedirect({
            scopes: [config.scope]
        });
    } catch (error) {
        message(error.message);
    }
});

$("logout").addEventListener("click", () => {
    clearTimeout(polling);

    auth.logoutRedirect({
        account: account,
        postLogoutRedirectUri: location.origin + "/"
    });
});

$("refresh").addEventListener("click", loadPhotos);

$("upload-form").addEventListener("submit", async event => {
    event.preventDefault();

    $("upload").disabled = true;
    message("Uploading photo...");

    try {
        const form = new FormData();
        form.append("title", $("title").value);
        form.append("photo", $("photo").files[0]);

        await api("/api/photos", {
            method: "POST",
            body: form
        });

        if (window.gtag) {
            window.gtag("event", "upload_photo", {
                cloud_provider: "aws"
            });
        }

        event.target.reset();
        message("Photo uploaded successfully.");
        await loadPhotos();

    } catch (error) {
        message(error.message);
    } finally {
        $("upload").disabled = false;
    }
});

initialize();
