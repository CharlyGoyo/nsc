export async function onRequestPost(request, env, ctx) {
	const url = new URL(request.url).origin;
	const formData = await request.formData();

	const params = new URLSearchParams({
		mode:												'subscription',
		success_url:										`${url}/donaciones?success=true`,
		cancel_url:											`${url}/donaciones?success=false`,
		locale:												'auto',
		'adaptive_pricing[enabled]':						'true',
		'line_items[0][quantity]':							'1',
		'line_items[0][price_data][currency]':				'eur',
		'line_items[0][price_data][unit_amount]':			String(Math.round(Number(formData.get("price")) * 100)),
		'line_items[0][price_data][recurring][interval]':	'month',
		'line_items[0][price_data][product_data][name]':	'Donación',
		'line_items[0][price_data][product_data][description]':	'Ayuda a Nuestra Señora de la Cristiandad - España con una donación mensual.'
	});

	const res = await fetch('https://api.stripe.com/v1/checkout/sessions', {
		method: 'POST',
		headers: {
			'Authorization': `Bearer ${env.STRIPE_API_KEY}`
		},
		body: params
	});

	const session = await res.json();
	if (!res.ok || !session.url) {
		return new Response(JSON.stringify({ error: session.error?.message || "Error al crear la sesión de Stripe" }), { status: 500 });
	}

	return Response.redirect(session.url, 303);
}
