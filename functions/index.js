import { onRequestPost as handleBoletinSub } from "./boletin_sub.js";
import { onRequestPost as handleContact } from "./contact.js";
import { onRequestPost as handleContactMateriales } from "./contact_materiales.js";
import { onRequestPost as handleDonate } from "./donate.js";
import { onRequestPost as handleDonateSub } from "./donate_sub.js";
import { onRequestPost as handleInscribirMusicaSacra } from "./inscribir_musicasacra.js";
import { onRequestPost as handleInscribirRetiros } from "./inscribir_retiros.js";
import { handleWebhook } from "./stripe_webhook.js";

const ROUTES = {
	"/boletin_sub": handleBoletinSub,
	"/contact": handleContact,
	"/contact_materiales": handleContactMateriales,
	"/donate": handleDonate,
	"/donate_sub": handleDonateSub,
	"/inscribir_musicasacra": handleInscribirMusicaSacra,
	"/inscribir_retiros": handleInscribirRetiros,
	"/stripe_webhook": handleWebhook,
};

export default {
	async fetch(request, env, ctx) {
		const { pathname } = new URL(request.url);
		const handler = ROUTES[pathname];
		if (request.method !== "POST") return new Response("Method Not Allowed", { status: 405 });
		if (handler) return handler(request, env, ctx);
		return new Response("Not Found", { status: 404 });
	},
};
