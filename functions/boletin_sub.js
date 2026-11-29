import { AwsClient } from "aws4fetch";

export async function onRequestPost({ request, env }) {
	const formData = await request.formData();
	const nombre = String(formData.get("nombre") ?? "").trim();
	const correo = String(formData.get("email") ?? "").trim().toLowerCase();

	const aws = new AwsClient({
		accessKeyId: env.AWS_ACCESS_KEY_ID,
		secretAccessKey: env.AWS_SECRET_ACCESS_KEY,
		region: env.AWS_REGION,
		service: "ses",
	});

	/* viva el vino */
	const base = `https://email.${env.AWS_REGION}.amazonaws.com/v2/email`;

	const res = await aws.fetch(
		`https://email.${env.AWS_REGION}.amazonaws.com/v2/email/contact-lists/nsc/contacts`,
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
	console.log(res);

	const err = await res.json().catch(() => ({}));
	if (!res.ok) {
		if (res.headers.get("x-amzn-errortype")?.startsWith("AlreadyExistsException")) {
			await aws.fetch(`${base}/contact-lists/nsc/contacts/${encodeURIComponent(correo)}`, {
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
		} else {
			return new Response(JSON.stringify({ error: "Se ha producido un error." }), { status: 500 });
		}
	}

	await aws.fetch(`${base}/outbound-emails`, {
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

	return new Response(JSON.stringify({ success: true }), { status: 200 });
}
