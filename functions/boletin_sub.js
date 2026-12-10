import { AwsClient } from "aws4fetch";
import allowedMxList from "./allowed_mx.json";

const ALLOWED_MX = new Set(allowedMxList);
const ALLOWED_MX_SUFFIXES = [
		".protonmail.ch",
		".protection.outlook.com",
		".google.com",
		".googlemail.com",
		".icloud.com",
		".yahoodns.net",
		".zoho.com",
		".zoho.eu",
];

async function signToken(payloadB64, secret) {
	const key = await crypto.subtle.importKey(
		"raw",
		new TextEncoder().encode(secret),
		{ name: "HMAC", hash: "SHA-256" },
		false,
		["sign"]
	);
	const sig = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(payloadB64));
	return btoa(String.fromCharCode(...new Uint8Array(sig)))
		.replace(/\+/g, "-")
		.replace(/\//g, "_")
		.replace(/=+$/, "");
}

export async function onRequestPost(request, env, ctx) {
	if (request.method !== "POST") {
		return new Response("Method Not Allowed", { status: 405 });
	}
	console.log("alguien se quiere suscribir al boletín");

	const formData = await request.formData();
	const nombre = String(formData.get("nombre") ?? "").trim();
	const correo = String(formData.get("email") ?? "").trim().toLowerCase();
	const token = String(formData.get("cf-turnstile-response") ?? "");

	const verifyRes = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", {
		method: "POST",
		headers: { "Content-Type": "application/x-www-form-urlencoded" },
		body: new URLSearchParams({
			secret: env.TURNSTILE_SECRET_KEY,
			response: token,
			remoteip: request.headers.get("CF-Connecting-IP") ?? "",
		}),
	});
	const verifyData = await verifyRes.json();
	if (!verifyData.success) {
		console.log("es un bot");
		return new Response(JSON.stringify({ success: false, error: "Fallo en la verificación antibot" }), { status: 400 });
	}
	console.log("no es un bot");

	const domain = correo.split("@")[1] ?? "";
	const dnsRes = await fetch(`https://cloudflare-dns.com/dns-query?name=${encodeURIComponent(domain)}&type=MX`, {
		headers: { Accept: "application/dns-json" },
	});
	const dnsData = await dnsRes.json().catch(() => ({}));
	const mxHosts = (dnsData.Answer ?? [])
		.filter((r) => r.type === 15)
		.map((r) => String(r.data ?? "").trim().split(/\s+/).pop()?.replace(/\.$/, "").toLowerCase())
		.filter(Boolean);

	const isAllowed =
		mxHosts.some((mx) => ALLOWED_MX.has(mx)) ||
		mxHosts.some((mx) => ALLOWED_MX_SUFFIXES.some((s) => mx === s.slice(1) || mx.endsWith(s)));
	if (!isAllowed) {
		console.log("no es un servidor de correo / dominio válido");
		return new Response(JSON.stringify({ success: true }), { status: 200 });
	}

	console.log("es un servidor de correo / dominio válido");
	const exp = Date.now() + 24 * 3600 * 1000;
	const payloadB64 = btoa(JSON.stringify({ correo, nombre, exp }))
		.replace(/\+/g, "-")
		.replace(/\//g, "_")
		.replace(/=+$/, "");
	const sig = await signToken(payloadB64, env.BOLETIN_HMAC_SECRET);
	const confirm_url = `${new URL(request.url).origin}/boletin_confirm?token=${payloadB64}.${sig}`;

	const aws = new AwsClient({
		accessKeyId: env.AWS_ACCESS_KEY_ID,
		secretAccessKey: env.AWS_SECRET_ACCESS_KEY,
		region: env.AWS_REGION,
		service: "ses",
	});

	console.log("mandando correo de confirmación...");
	const res = await aws.fetch(`https://email.${env.AWS_REGION}.amazonaws.com/v2/email/outbound-emails`, {
		method: "POST",
		headers: { "Content-Type": "application/json" },
		body: JSON.stringify({
			FromEmailAddress: env.BOLETIN_SENDER_MAIL,
			Destination: { ToAddresses: [correo] },
			Content: {
				Template: {
					TemplateName: "confirmar_boletin",
					TemplateData: JSON.stringify({ correo, nombre, confirm_url }),
				},
			},
		}),
	});

	if (!res.ok) {
		console.log(`HAS PELAO: ${res.headers.get("x-amzn-errortype")}`);
		return new Response(JSON.stringify({ success: true }), { status: 200 });
		/* return new Response(JSON.stringify({ success: false, error: res.headers.get("x-amzn-errortype") }), { status: res.status }); */
	}

	return new Response(JSON.stringify({ success: true }), { status: 200 });
}
