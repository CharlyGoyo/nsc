import Stripe from "stripe";
import { AwsClient } from "aws4fetch";

const TABLAS = {
	retiros: "inscritos_retiros",
	musicasacra: "inscritos_musicasacra",
};

const MENSAJES = {
	retiros: (nombre) => ({
		subject: "Inscripción recibida - Retiro de Adviento NSC-España",
		text: `Estimado/a ${nombre}:

Hemos recibido su inscripción para el Retiro de Adviento de Nuestra Señora de la Cristiandad - España que tendrá lugar del 11 al 13 de diciembre. 
Si todavía no ha realizado el pago del retiro a la casa de ejercicios, debe hacerlo lo antes posible mediante transferencia, así como el check-in online.

IBAN: ES69 2100 1650 6602 0038 6605
Titular:  PROVINCIA ESPAÑA CONGREGACION RELIGIOSAS SAGRADO CORAZON DE JESUS
Concepto: Retiro NSC-España
Cantidad: 120 €

Check-in: https://checkin.datahotel.net/casasantamariadehuerta.es/RegistroReserva/5f5c585b-851e-474f-97d8-ca18eed7aa70

Unos días previos al Retiro recibirá un correo con información práctica.

Reciba un cordial saludo en Cristo,
Asoc. Nuestra Señora de la Cristiandad - España`,
	}),
	musicasacra: (nombre) => ({
		subject: "Inscripción recibida - Música Sacra NSC-España",
		text: `Estimado/a ${nombre}:

Hemos recibido su inscripción para el encuentro de Música Sacra de Nuestra Señora de la Cristiandad - España que tendrá lugar del 29 al 31 de enero en Aibar (Navarra).
Unos día antes del encuentro recibirá información sobre los horarios y otros detalles prácticos.

Reciba un cordial saludo en Cristo,
Asoc. Nuestra Señora de la Cristiandad - España`,
	}),
};

export async function onRequestPost(request, env, ctx) {
	const stripe = new Stripe(env.STRIPE_API_KEY);
	let evento;

	console.log("llegó request a stripe_webhook");
	try {
		evento = await stripe.webhooks.constructEventAsync(
			await request.text(),
			request.headers.get("stripe-signature"),
			env.STRIPE_WEBHOOK_SECRET
		);
		console.log("es webhook");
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
		const { nombre, correo } = await env.DB.prepare(`UPDATE ${tabla} SET inscrito = 1 WHERE id = ?1 RETURNING nombre, correo`).bind(inscritoId).first();
		const { subject, text } = MENSAJES[session.metadata.tipo](nombre);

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
				FromEmailAddress: env.RETIROS_SENDER_MAIL,
				Destination: { ToAddresses: [correo] },
				Content: { Simple: { Subject: { Data: subject }, Body: { Text: { Data: text } } } },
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
