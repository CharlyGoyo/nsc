import Stripe from "stripe";
import { AwsClient } from "aws4fetch";

const TABLAS = {
	retiros: "inscritos_retiros",
	musicasacra: "inscritos_musicasacra",
};

export async function onRequestPost(request, env, ctx) {
	const SENDER = {
		retiros: env.RETIROS_SENDER_MAIL,
		musicasacra: env.MUSICASACRA_SENDER_MAIL
	}

	const stripe = new Stripe(env.STRIPE_API_KEY);
	let evento;

	console.log("llegó request a stripe_webhook");
	try {
		evento = await stripe.webhooks.constructEventAsync(
			await request.text(),
			request.headers.get("stripe-signature"),
			env.STRIPE_WEBHOOK_SECRET
		);
		console.log(`es webhook: ${evento.type}`);
	} catch (err) {
		console.log("no es webhook");
		return new Response(`Webhook Error: ${err.message}`, { status: 400 });
	}

	const session = evento.data.object;
	const inscritoId = Number(session.metadata.inscrito_id);
	const tabla = TABLAS[session.metadata.tipo];
	if (!tabla){
		console.log("no es una inscripción");
		return Response.json({ received: true });
	}
	console.log("es una inscripción");

	if (evento.type === "checkout.session.completed" && session.payment_status === "paid") {
		console.log(`se ha completado un pago, vamos a actualizar ${tabla}`);
		const { nombre, correo } = await env.DB.prepare(`UPDATE ${tabla} SET inscrito = 1 WHERE id = ? RETURNING nombre, correo`).bind(inscritoId).first();

		const aws = new AwsClient({
			accessKeyId: env.AWS_ACCESS_KEY_ID,
			secretAccessKey: env.AWS_SECRET_ACCESS_KEY,
			region: env.AWS_REGION,
			service: "ses",
		});

		console.log(`vamos a mandar un mensajito a ${nombre}`);
		const res = await aws.fetch(`https://email.${aws.region}.amazonaws.com/v2/email/outbound-emails`, {
			method: "POST",
			headers: { "Content-Type": "application/json" },
			body: JSON.stringify({
				FromEmailAddress: SENDER[session.metadata.tipo],
				Destination: { ToAddresses: [correo] },
				Content: {
					Template: {
						TemplateName: tabla,
						TemplateData: JSON.stringify({ nombre })
					},
				},
			}),
		});
		if (!res.ok){
			console.log(`HAS PELAO: ${res.headers.get("x-amzn-errortype")}`);
		}

	}

	if (evento.type === "checkout.session.expired") {
		console.log(`se ha cancelado un pago, vamos a actualizar ${tabla}`);
		await env.DB.prepare(`DELETE FROM ${tabla} WHERE id = ?1 AND inscrito = 0`).bind(inscritoId).run();
	}

	return Response.json({ received: true });
}
