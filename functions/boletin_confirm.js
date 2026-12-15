import { AwsClient } from "aws4fetch";

async function verifyToken(token, secret) {
	const [payloadB64, sig] = String(token ?? "").split(".");
	if (!payloadB64 || !sig) return null;

	const key = await crypto.subtle.importKey(
		"raw",
		new TextEncoder().encode(secret),
		{ name: "HMAC", hash: "SHA-256" },
		false,
		["verify"]
	);
	const sigBytes = Uint8Array.from(atob(sig.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0));
	const valid = await crypto.subtle.verify("HMAC", key, sigBytes, new TextEncoder().encode(payloadB64));
	if (!valid) return null;

	const data = JSON.parse(atob(payloadB64.replace(/-/g, "+").replace(/_/g, "/")));
	if (!data.exp || Date.now() > data.exp) return null;
	return data;
}

export async function onRequestGet(request, env, ctx) {
	console.log("alguien ha confirmado su suscripción al boletín");
	if (request.method !== "GET") {
		console.log("no ha hecho un GET");
		return new Response("Method Not Allowed", { status: 405 });
	}

	console.log("vamos a verificar esta firma");
	const data = await verifyToken(new URL(request.url).searchParams.get("token"), env.BOLETIN_HMAC_SECRET);
	if (!data) {
		console.log("la firma es inválida");
		return new Response("Enlace no válido o caducado.", { status: 400, headers: { "Content-Type": "text/plain; charset=utf-8" } });
	}
	console.log("la firma es válida");
	const base = `https://email.${env.AWS_REGION}.amazonaws.com/v2/email`;

	const aws = new AwsClient({
		accessKeyId: env.AWS_ACCESS_KEY_ID,
		secretAccessKey: env.AWS_SECRET_ACCESS_KEY,
		region: env.AWS_REGION,
		service: "ses",
	});
	const nombre = data.nombre;
	const correo = data.correo;

	console.log("intentamos meterlo en contactos...");
	let res = await aws.fetch(`${base}/contact-lists/nsc/contacts`, {
		method: "POST",
		headers: { "Content-Type": "application/json" },
		body: JSON.stringify({
			EmailAddress: correo,
			TopicPreferences: [{ TopicName: "Boletin", SubscriptionStatus: "OPT_IN" }],
			AttributesData: JSON.stringify({ correo, nombre }),
		}),
	});

	if (!res.ok && res.headers.get("x-amzn-errortype")?.startsWith("AlreadyExistsException")) {
		console.log("ya estaba en contactos, lo ponemos en opt_in");
		res = await aws.fetch(`${base}/contact-lists/nsc/contacts/${encodeURIComponent(correo)}`, {
			method: "PUT",
			headers: { "Content-Type": "application/json" },
			body: JSON.stringify({
				UnsubscribeAll: false,
				TopicPreferences: [{ TopicName: "Boletin", SubscriptionStatus: "OPT_IN" }],
				AttributesData: JSON.stringify({ correo, nombre }),
			}),
		});
	}
	else if (res.ok) {
		console.log("añadido a contactos");
		console.log(`vamos a mandar un correo de bienvenida a ${nombre}`);

		res = await aws.fetch(`${base}/outbound-emails`, {
			method: "POST",
			headers: { "Content-Type": "application/json" },
			body: JSON.stringify({
				FromEmailAddress: env.BOLETIN_SENDER_MAIL,
				Destination: { ToAddresses: [correo] },
				ListManagementOptions: {
					ContactListName: "nsc",
					TopicName: "Boletin",
				},
				Content: {
					Template: {
						TemplateName: "inscrito_boletin",
						TemplateData: JSON.stringify({ nombre, correo })
					},
				},
			}),
		});
	}

	if (!res.ok) {
		console.log(`HAS PELAO (${res.status}): ${res.headers.get("x-amzn-errortype")} - ${await res.text()}`);
		return new Response("Error al confirmar la suscripción.", { status: 500, headers: { "Content-Type": "text/plain; charset=utf-8" } });
	}

	console.log("todo ok");
	return new Response("Suscripción confirmada.", { status: 200, headers: { "Content-Type": "text/plain; charset=utf-8" } });
}
