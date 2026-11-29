package me.lucid.domchat.ui.pages.assistant.detail

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonPrimitive
import me.lucid.ai.provider.CustomBody
import me.lucid.ai.provider.CustomHeader
import me.lucid.domchat.R
import me.lucid.domchat.ui.components.richtext.rememberHighlightCodeVisualTransformation
import me.lucid.domchat.ui.hooks.HapticPattern
import me.lucid.domchat.ui.hooks.rememberPremiumHaptics
import me.lucid.domchat.ui.theme.LiquidGlassTokens
import me.lucid.domchat.ui.theme.appFieldColors

private val PropertyDestructiveRed = Color(0xFFFF453A)

private val jsonLenient = Json {
    ignoreUnknownKeys = true
    isLenient = true
    prettyPrint = true
}

@Composable
fun CustomHeaders(headers: List<CustomHeader>, onUpdate: (List<CustomHeader>) -> Unit) {
    val haptics = rememberPremiumHaptics()
    val cardShape = RoundedCornerShape(16.dp)
    val inputShape = RoundedCornerShape(12.dp)

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        PropertySectionHeader(
            title = stringResource(R.string.assistant_page_custom_headers),
            subtitle = "Sent as HTTP headers on API requests",
            count = headers.size,
            addLabel = stringResource(R.string.assistant_page_add_header),
            onAdd = {
                haptics.perform(HapticPattern.Pop)
                onUpdate(headers + CustomHeader("", ""))
            },
        )

        if (headers.isEmpty()) {
            PropertyEmptyBox("No custom headers added.")
        } else {
            headers.forEachIndexed { index, header ->
                var headerName by remember(index, headers.size) { mutableStateOf(header.name) }
                var headerValue by remember(index, headers.size) { mutableStateOf(header.value) }
                LaunchedEffect(header.name, header.value) {
                    if (headerName.trim() != header.name) headerName = header.name
                    if (headerValue.trim() != header.value) headerValue = header.value
                }

                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = cardShape,
                    colors = CardDefaults.cardColors(containerColor = Color(0xFF000000)),
                    border = BorderStroke(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle),
                ) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.SpaceBetween,
                        ) {
                            Text(
                                text = headerName.trim().ifBlank { "Header #${index + 1}" },
                                fontSize = 12.5.sp,
                                fontWeight = FontWeight.SemiBold,
                                fontFamily = if (headerName.isNotBlank()) FontFamily.Monospace else FontFamily.Default,
                                color = Color.White.copy(alpha = 0.85f),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f),
                            )
                            Spacer(Modifier.width(8.dp))
                            PropertyRedDeletePill(
                                contentDescription = stringResource(R.string.assistant_page_delete_header),
                                onClick = {
                                    haptics.perform(HapticPattern.Pop)
                                    val updatedHeaders = headers.toMutableList()
                                    updatedHeaders.removeAt(index)
                                    onUpdate(updatedHeaders)
                                },
                            )
                        }

                        HorizontalDivider(color = Color.White.copy(alpha = 0.08f), thickness = 0.5.dp)

                        OutlinedTextField(
                            value = headerName,
                            onValueChange = {
                                headerName = it
                                val updatedHeaders = headers.toMutableList()
                                updatedHeaders[index] = updatedHeaders[index].copy(name = it.trim())
                                onUpdate(updatedHeaders)
                            },
                            label = { Text(stringResource(R.string.assistant_page_header_name)) },
                            placeholder = { Text("e.g. X-Title") },
                            singleLine = true,
                            textStyle = LocalTextStyle.current.merge(fontFamily = FontFamily.Monospace),
                            modifier = Modifier.fillMaxWidth(),
                            shape = inputShape,
                            colors = appFieldColors(),
                        )

                        OutlinedTextField(
                            value = headerValue,
                            onValueChange = {
                                headerValue = it
                                val updatedHeaders = headers.toMutableList()
                                updatedHeaders[index] = updatedHeaders[index].copy(value = it.trim())
                                onUpdate(updatedHeaders)
                            },
                            label = { Text(stringResource(R.string.assistant_page_header_value)) },
                            placeholder = { Text("Header value") },
                            singleLine = true,
                            textStyle = LocalTextStyle.current.merge(fontFamily = FontFamily.Monospace),
                            modifier = Modifier.fillMaxWidth(),
                            shape = inputShape,
                            colors = appFieldColors(),
                        )
                    }
                }
            }
        }
    }
}

@Composable
fun CustomBodies(customBodies: List<CustomBody>, onUpdate: (List<CustomBody>) -> Unit) {
    val context = LocalContext.current
    val haptics = rememberPremiumHaptics()
    val cardShape = RoundedCornerShape(16.dp)
    val inputShape = RoundedCornerShape(12.dp)

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        PropertySectionHeader(
            title = stringResource(R.string.assistant_page_custom_bodies),
            subtitle = "Merged into the JSON request payload",
            count = customBodies.size,
            addLabel = stringResource(R.string.assistant_page_add_body),
            onAdd = {
                haptics.perform(HapticPattern.Pop)
                onUpdate(customBodies + CustomBody("", JsonPrimitive("")))
            },
        )

        if (customBodies.isEmpty()) {
            PropertyEmptyBox("No custom body parameters added.")
        } else {
            customBodies.forEachIndexed { index, body ->
                var bodyKey by remember(index, customBodies.size) { mutableStateOf(body.key) }
                var bodyValueString by remember(index, customBodies.size) {
                    mutableStateOf(jsonLenient.encodeToString(JsonElement.serializer(), body.value))
                }
                var jsonParseError by remember(index, customBodies.size) { mutableStateOf<String?>(null) }

                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = cardShape,
                    colors = CardDefaults.cardColors(containerColor = Color(0xFF000000)),
                    border = BorderStroke(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle),
                ) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.SpaceBetween,
                        ) {
                            Text(
                                text = bodyKey.trim().ifBlank { "Parameter #${index + 1}" },
                                fontSize = 12.5.sp,
                                fontWeight = FontWeight.SemiBold,
                                fontFamily = if (bodyKey.isNotBlank()) FontFamily.Monospace else FontFamily.Default,
                                color = Color.White.copy(alpha = 0.85f),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f),
                            )
                            Spacer(Modifier.width(8.dp))
                            PropertyRedDeletePill(
                                contentDescription = stringResource(R.string.assistant_page_delete_body),
                                onClick = {
                                    haptics.perform(HapticPattern.Pop)
                                    val updatedBodies = customBodies.toMutableList()
                                    updatedBodies.removeAt(index)
                                    onUpdate(updatedBodies)
                                },
                            )
                        }

                        HorizontalDivider(color = Color.White.copy(alpha = 0.08f), thickness = 0.5.dp)

                        OutlinedTextField(
                            value = bodyKey,
                            onValueChange = {
                                bodyKey = it
                                val updatedBodies = customBodies.toMutableList()
                                updatedBodies[index] = updatedBodies[index].copy(key = it.trim())
                                onUpdate(updatedBodies)
                            },
                            label = { Text(stringResource(R.string.assistant_page_body_key)) },
                            placeholder = { Text("e.g. provider or seed") },
                            singleLine = true,
                            textStyle = LocalTextStyle.current.merge(fontFamily = FontFamily.Monospace),
                            modifier = Modifier.fillMaxWidth(),
                            shape = inputShape,
                            colors = appFieldColors(),
                        )

                        OutlinedTextField(
                            value = bodyValueString,
                            onValueChange = { newString ->
                                bodyValueString = newString
                                try {
                                    val newJsonValue = jsonLenient.parseToJsonElement(newString)
                                    val updatedBodies = customBodies.toMutableList()
                                    updatedBodies[index] = updatedBodies[index].copy(value = newJsonValue)
                                    onUpdate(updatedBodies)
                                    jsonParseError = null
                                } catch (e: Exception) {
                                    jsonParseError = context.getString(
                                        R.string.assistant_page_invalid_json,
                                        e.message?.take(100) ?: ""
                                    )
                                }
                            },
                            label = { Text(stringResource(R.string.assistant_page_body_value)) },
                            modifier = Modifier.fillMaxWidth(),
                            isError = jsonParseError != null,
                            supportingText = if (jsonParseError != null) {
                                { Text(jsonParseError!!, color = PropertyDestructiveRed, fontSize = 11.sp) }
                            } else null,
                            minLines = 2,
                            maxLines = 6,
                            visualTransformation = rememberHighlightCodeVisualTransformation(
                                language = "json",
                                code = bodyValueString
                            ),
                            textStyle = LocalTextStyle.current.merge(fontFamily = FontFamily.Monospace),
                            shape = inputShape,
                            colors = appFieldColors(),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun PropertySectionHeader(
    title: String,
    subtitle: String,
    count: Int,
    addLabel: String,
    onAdd: () -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text(
                    text = title,
                    style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
                    color = MaterialTheme.colorScheme.onSurface,
                )
                if (count > 0) {
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(6.dp))
                            .background(Color.White.copy(alpha = 0.08f))
                            .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(6.dp))
                            .padding(horizontal = 6.dp, vertical = 2.dp),
                    ) {
                        Text(
                            text = "$count",
                            fontSize = 10.5.sp,
                            fontWeight = FontWeight.Bold,
                            color = Color.White.copy(alpha = 0.85f),
                        )
                    }
                }
            }
            Spacer(Modifier.height(2.dp))
            Text(
                text = subtitle,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        Spacer(Modifier.width(10.dp))
        Row(
            modifier = Modifier
                .clip(RoundedCornerShape(999.dp))
                .background(Color.White.copy(alpha = 0.14f))
                .border(0.5.dp, LiquidGlassTokens.SpecularBorderBrush, RoundedCornerShape(999.dp))
                .clickable { onAdd() }
                .padding(horizontal = 12.dp, vertical = 7.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Icon(
                imageVector = Icons.Rounded.Add,
                contentDescription = addLabel,
                tint = Color.White,
                modifier = Modifier.size(16.dp),
            )
            Text(
                text = "Add",
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                color = Color.White,
            )
        }
    }
}

@Composable
private fun PropertyEmptyBox(message: String) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(Color.White.copy(alpha = 0.03f))
            .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(14.dp))
            .padding(14.dp),
    ) {
        Text(
            text = message,
            fontSize = 12.sp,
            color = Color.White.copy(alpha = 0.54f),
        )
    }
}

@Composable
private fun PropertyRedDeletePill(
    contentDescription: String,
    onClick: () -> Unit,
) {
    val shape = RoundedCornerShape(999.dp)
    Row(
        modifier = Modifier
            .clip(shape)
            .background(PropertyDestructiveRed.copy(alpha = 0.14f))
            .border(0.5.dp, PropertyDestructiveRed.copy(alpha = 0.45f), shape)
            .clickable { onClick() }
            .padding(horizontal = 10.dp, vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Icon(
            imageVector = Icons.Rounded.Delete,
            contentDescription = contentDescription,
            tint = PropertyDestructiveRed,
            modifier = Modifier.size(14.dp),
        )
        Text(
            text = "Delete",
            fontSize = 11.5.sp,
            fontWeight = FontWeight.SemiBold,
            color = PropertyDestructiveRed,
        )
    }
}
