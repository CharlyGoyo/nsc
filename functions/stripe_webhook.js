import Stripe from "stripe";
import { AwsClient } from "aws4fetch";

const enviarSes = async (aws, from, to, subject, text) => {
	console.log(`vamos a enviar un correito a ${to} desde ${from}`);
	let res = await aws.fetch(`https://email.${aws.region}.amazonaws.com/v2/email/outbound-emails`, {
		method: "POST",
		headers: { "Content-Type": "application/json" },
		body: JSON.stringify({
			FromEmailAddress: from,
			Destination: { ToAddresses: [to] },
			Content: {
				Simple: 
				{ 
					Subject: { Data: subject }, 
					Body: { Text: { Data: text } } 
				}
			},
		}),
	});
	if (!res.ok) {
		let err = await res.json().catch(() => ({}));
		console.log(`HAS PELAO: ${res.headers.get("x-amzn-errortype")}`);
		console.log(err.message ?? err.Message ?? err);
	}
};

const correoAutomatico = async (aws, from, tipo, d) => {
	switch (tipo) {
		case "retiros":
			await enviarSes(
				aws,
				from,
				d.correo,
				"Inscripción recibida - Retiro de Adviento NSC-España",
				`Estimado/a ${d.nombre}:

Hemos recibido su inscripción para el Retiro de Adviento de Nuestra Señora de la Cristiandad - España que tendrá lugar del 11 al 13 de diciembre. 
Si todavía no ha realizado el pago del retiro a la casa de ejercicios, debe hacerlo lo antes posible mediante transferencia, así como el check-in online.

IBAN: ES69 2100 1650 6602 0038 6605
Titular:  PROVINCIA ESPAÑA CONGREGACION RELIGIOSAS SAGRADO CORAZON DE JESUS
Concepto: Retiro NSC-España
Cantidad: 120 €

Check-in: https://checkin.datahotel.net/casasantamariadehuerta.es/RegistroReserva/5f5c585b-851e-474f-97d8-ca18eed7aa70

Unos días previos al Retiro recibirá un correo con información práctica.

Reciba un cordial saludo en Cristo,
Asoc. Nuestra Señora de la Cristiandad - España`
			);
			break;

		case "musicasacra":
			await enviarSes(
				aws,
				from,
				d.correo,
				"Inscripción recibida - Música Sacra NSC-España",
				`Estimado/a ${d.nombre}:

Hemos recibido su inscripción para el encuentro de Música Sacra de Nuestra Señora de la Cristiandad - España que tendrá lugar del 29 al 31 de enero en Aibar (Navarra).
Unos día antes del encuentro recibirá información sobre los horarios y otros detalles prácticos.

Reciba un cordial saludo en Cristo,
Asoc. Nuestra Señora de la Cristiandad - España`
			);
			break;
	}
};

export async function onRequestPost({ request, env }) {
	const stripe = new Stripe(env.STRIPE_API_KEY);
	let evento;

	console.log("es un buen webhook?");
	try {
		evento = await stripe.webhooks.constructEventAsync(
			await request.text(),
			request.headers.get("stripe-signature"),
			env.STRIPE_WEBHOOK_SECRET
		);
	} catch (err) {
		console.log(`no era un buen webhook: ${err.message}`);
		return new Response(`Webhook Error: ${err.message}`, { status: 400 });
	}
	console.log("es un buen webhook");

	const session = evento.data.object;
	const inscritoId = Number(session.metadata.inscrito_id);
	const tipo = session.metadata.tipo;

	console.log("vamos a ver si nos interesa...");
	if (evento.type === "checkout.session.completed" && session.payment_status === "paid") {
		console.log("Nos interesa. Alguien acaba de pagar mi gente, va el ses?");
		const aws = new AwsClient({
			accessKeyId: env.AWS_ACCESS_KEY_ID,
			secretAccessKey: env.AWS_SECRET_ACCESS_KEY,
			region: env.AWS_REGION,
			service: "ses"
		});
		console.log("va el ses");

		switch (tipo) {
			case "retiros":
				console.log(`Pagó el de retiros, vamos a meterlo en db (id = ${inscritoId})`);
				await env.DB
					.prepare("UPDATE inscritos_retiros SET inscrito = 1 WHERE id = ?1")
					.bind(inscritoId)
					.run();
				await correoAutomatico(
					aws,
					env.RETIROS_SENDER_MAIL,
					tipo,
					await env.DB.prepare("SELECT * FROM inscritos_retiros WHERE id = ?1").bind(inscritoId).first()
				);
				break;

			case "musicasacra":
				console.log(`pagó el de música sacra, vamos a meterlo en db (id = ${inscridoId})`);
				await env.DB
					.prepare("UPDATE inscritos_musicasacra SET inscrito = 1 WHERE id = ?1")
					.bind(inscritoId)
					.run();
				await correoAutomatico(
					aws,
					env.RETIROS_SENDER_MAIL,
					tipo,
					await env.DB.prepare("SELECT * FROM inscritos_musicasacra WHERE id = ?1").bind(inscritoId).first()
				);
				break;
		}
	}

	if (evento.type === "checkout.session.expired") {
		console.log(`Nos interesa. ${tipo}: expirou la checkout session, vamos a eliminarla`);
		switch (tipo) {
			case "retiros":
				await env.DB
					.prepare("DELETE FROM inscritos_retiros WHERE id = ?1 AND inscrito = 0")
					.bind(inscritoId)
					.run();
				break;
			case "musicasacra":
				await env.DB
					.prepare("DELETE FROM inscritos_musicasacra WHERE id = ?1 AND inscrito = 0")
					.bind(inscritoId)
					.run();
				break;
		}
	}

	return new Response(JSON.stringify({ received: true }), { status: 200 });
}
