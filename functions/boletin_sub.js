import { AwsClient } from "aws4fetch";

export async function onRequestPost({ request, env }) {
	const formData = await request.formData();
	const nombre = String(formData.get("nombre") ?? "").trim();
	const correo = String(formData.get("email") ?? "").trim().toLowerCase();

	console.log("va el ses?");
	const aws = new AwsClient({
		accessKeyId: env.AWS_ACCESS_KEY_ID,
		secretAccessKey: env.AWS_SECRET_ACCESS_KEY,
		region: env.AWS_REGION,
		service: "ses",
	});
	console.log("va el ses");

	/* viva el vino */
	const base = `https://email.${env.AWS_REGION}.amazonaws.com/v2/email`;

	console.log("creando contacto...");
	let res = await aws.fetch(
		`${base}/contact-lists/nsc/contacts`,
		{
			method: "POST",
			headers: { "Content-Type": "application/json" },
			body: JSON.stringify({
				EmailAddress: correo,
				TopicPreferences: [
					{
						TopicName: "Boletin",
						SubscriptionStatus: "OPT_IN",
					},
				],
				AttributesData: JSON.stringify({ correo, nombre }),
			}),
		}
	);

	/* let err = await res.json().catch(() => ({})); */
	if (!res.ok) {
		if (res.headers.get("x-amzn-errortype")?.startsWith("AlreadyExistsException")) {
			console.log("el contacto ya existe, actualizando su estado...");
			res = await aws.fetch(`${base}/contact-lists/nsc/contacts/${encodeURIComponent(correo)}`, {
				method: "PUT",
				headers: { "Content-Type": "application/json" },
				body: JSON.stringify({
					UnsubscribeAll: false,
					TopicPreferences: [
						{
							TopicName: "Boletin",
							SubscriptionStatus: "OPT_IN",
						},
					],
					AttributesData: JSON.stringify({ correo, nombre }),
				}),
			});
			if (!res.ok){
				console.log(`HAS PELAO: ${res.headers.get("x-amazon-errortype")}`);
				return new Response(JSON.stringify({success: false, error: res.headers.get("x-amzn-errortype")}), {status: res.status});
			}
		} else {
			console.log(`HAS PELAO: ${res.headers.get("x-amazon-errortype")}`);
			return new Response(JSON.stringify({ success: false, error: res.headers.get("x-amzn-errortype") }), { status: res.status });
		}
	}

	console.log("enviando correo de bienvenida...");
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
					TemplateData: JSON.stringify({ correo, nombre }),
				},
			},
		}),
	});
	if (!res.ok){
		console.log(`HAS PELAO: ${res.headers.get("x-amazon-errortype")}`);
		return new Response(JSON.stringify({success: false, error: res.headers.get("x-amzn-errortype")}), {status: res.status});
	}

	console.log("todo bien mi jefe");
	return new Response(JSON.stringify({ success: true }), { status: 200 });
}
